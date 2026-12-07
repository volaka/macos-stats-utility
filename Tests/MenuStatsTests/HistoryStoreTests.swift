import Foundation
import SQLite3
import Testing
@testable import MenuStatsCore

private func tempDB() -> URL {
    FileManager.default.temporaryDirectory
        .appending(path: UUID().uuidString)
        .appending(path: "history.sqlite")
}

@MainActor private func makeSettings(interval: Double = 2) -> Settings {
    let settings = Settings(defaults: UserDefaults(suiteName: UUID().uuidString)!)
    settings.interval = interval
    return settings
}

@Test func storeRoundTripsSamplesInTimeOrder() async {
    let store = HistoryStore(url: tempDB())
    await store.append([
        .init(series: .cpu, ts: 20, value: 0.2), .init(series: .cpu, ts: 10, value: 0.1),
        .init(series: .netUp, ts: 15, value: 500)
    ])
    await store.flush()
    #expect(await store.recent(.cpu, since: 0, limit: 10).map(\.value) == [0.1, 0.2])
    #expect(await store.recent(.netUp, since: 0, limit: 10).count == 1)
}

@Test func unflushedSamplesAreNotOnDisk() async {
    let url = tempDB()
    let store = HistoryStore(url: url)
    await store.append([.init(series: .cpu, ts: 1, value: 0.5)])
    #expect(await HistoryStore(url: url).recent(.cpu, since: 0, limit: 10).isEmpty)
}

@Test func recentHonoursCutoffAndLimitKeepingNewest() async {
    let store = HistoryStore(url: tempDB())
    await store.append((1...10).map { .init(series: .cpu, ts: Double($0), value: Double($0)) })
    await store.flush()
    #expect(await store.recent(.cpu, since: 3, limit: 4).map(\.ts) == [7, 8, 9, 10])
    #expect(await store.recent(.cpu, since: 9, limit: 4).map(\.ts) == [9, 10])
}

@Test func pruneDeletesOlderRows() async {
    let store = HistoryStore(url: tempDB())
    await store.append([100, 200, 300].map { .init(series: .memory, ts: $0, value: 1) })
    await store.flush()
    await store.prune(olderThan: 250)
    #expect(await store.recent(.memory, since: 0, limit: 10).map(\.ts) == [300])
}

@Test func corruptFileIsMovedAsideAndStoreStillWorks() async throws {
    let url = tempDB()
    try FileManager.default.createDirectory(
        at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
    try Data("not a database".utf8).write(to: url)
    let store = HistoryStore(url: url)
    #expect(await store.isPersistent)
    let siblings = try FileManager.default.contentsOfDirectory(atPath: url.deletingLastPathComponent().path)
    #expect(siblings.contains { $0.hasPrefix("history.sqlite.corrupt-") })
    await store.append([.init(series: .gpu, ts: 1, value: 0.3)])
    await store.flush()
    #expect(await store.recent(.gpu, since: 0, limit: 5).count == 1)
}

@Test func unopenableLocationIsNotPersistentAndNoOps() async throws {
    // A path beneath a regular file can neither be opened nor recovered.
    let file = tempDB()
    try FileManager.default.createDirectory(
        at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
    try Data("x".utf8).write(to: file)
    let store = HistoryStore(url: file.appending(path: "nested/history.sqlite"))
    #expect(await store.isPersistent == false)
    await store.append([.init(series: .cpu, ts: 1, value: 1)])
    await store.flush()
    await store.prune(olderThan: 10)
    #expect(await store.recent(.cpu, since: 0, limit: 5).isEmpty)
}

@Test func schemaMatchesSpec() async {
    let url = tempDB()
    let store = HistoryStore(url: url)
    await store.append([.init(series: .diskRead, ts: 5, value: 7)])
    await store.flush()

    var conn: OpaquePointer?
    #expect(sqlite3_open_v2(url.path, &conn, SQLITE_OPEN_READONLY, nil) == SQLITE_OK)
    defer { sqlite3_close(conn) }
    func text(_ sql: String) -> String? {
        var statement: OpaquePointer?
        guard sqlite3_prepare_v2(conn, sql, -1, &statement, nil) == SQLITE_OK else { return nil }
        defer { sqlite3_finalize(statement) }
        guard sqlite3_step(statement) == SQLITE_ROW, let raw = sqlite3_column_text(statement, 0) else { return nil }
        return String(cString: raw)
    }
    #expect(text("SELECT series || '|' || ts || '|' || value FROM samples") == "disk.read|5.0|7.0")
    #expect(text("SELECT value FROM meta WHERE key = 'schema_version'") == "1")
    #expect(text("SELECT name FROM sqlite_master WHERE type = 'index' AND tbl_name = 'samples'") != nil)
    #expect(text("PRAGMA journal_mode") == "wal")
}

@MainActor @Test func monitorRestoresRecentSamplesIntoHistories() async {
    let store = HistoryStore(url: tempDB())
    let now = 10_000.0
    await store.append([
        .init(series: .cpu, ts: now - 5, value: 0.6), .init(series: .cpu, ts: now - 10, value: 0.4),
        .init(series: .battery, ts: now - 1, value: 0.9)
    ])
    await store.flush()
    let monitor = Monitor(settings: makeSettings(), store: store, now: { now })
    await monitor.restore()
    #expect(monitor.cpuHistory.values == [0.4, 0.6])
    #expect(monitor.batteryHistory.values == [0.9])
    #expect(monitor.memoryHistory.values.isEmpty)
}

@MainActor @Test func monitorSkipsSamplesOlderThanWindow() async {
    let store = HistoryStore(url: tempDB())
    let now = 10_000.0
    await store.append([.init(series: .cpu, ts: now - 1000, value: 0.5)])
    await store.flush()
    let monitor = Monitor(settings: makeSettings(interval: 2), store: store, now: { now })
    await monitor.restore()
    #expect(monitor.cpuHistory.values.isEmpty)
}

@MainActor @Test func maintenancePrunesAtLaunchAndFlushesOnCadence() async {
    let url = tempDB()
    let store = HistoryStore(url: url)
    let settings = makeSettings()
    settings.retention = 3600
    await store.append([.init(series: .cpu, ts: 10, value: 1), .init(series: .cpu, ts: 9_000, value: 2)])
    await store.flush()
    let monitor = Monitor(settings: settings, store: store, now: { 10_000 })

    await monitor.historyMaintenance()  // launch prune: cutoff 10_000 - 3600
    #expect(await store.recent(.cpu, since: 0, limit: 10).map(\.ts) == [9_000])
    #expect(monitor.secondsSincePrune == 0)

    await store.append([.init(series: .cpu, ts: 9_500, value: 3)])
    monitor.secondsSinceFlush = 29
    await monitor.historyMaintenance()  // below 30 s: nothing written yet
    #expect(await HistoryStore(url: url).recent(.cpu, since: 0, limit: 10).count == 1)
    monitor.secondsSinceFlush = 30
    await monitor.historyMaintenance()
    #expect(await HistoryStore(url: url).recent(.cpu, since: 0, limit: 10).count == 2)
    #expect(monitor.secondsSinceFlush == 0)
}
