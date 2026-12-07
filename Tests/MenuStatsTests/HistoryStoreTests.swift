import Foundation
import SQLite3
import Testing
@testable import MenuStatsCore

/// A database location in its own directory, removed when the test releases it.
final class TempDB {
    let directory = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
    var url: URL { directory.appending(path: "history.sqlite") }

    deinit { try? FileManager.default.removeItem(at: directory) }
}

@MainActor private func makeSettings(interval: Double = 2) -> Settings {
    let settings = Settings(defaults: UserDefaults(suiteName: UUID().uuidString)!)
    settings.interval = interval
    return settings
}

@Test func storeRoundTripsSamplesInTimeOrder() async {
    let temp = TempDB()
    defer { withExtendedLifetime(temp) {} }
    let store = HistoryStore(url: temp.url)
    await store.append([
        .init(series: .cpu, ts: 20, value: 0.2), .init(series: .cpu, ts: 10, value: 0.1),
        .init(series: .netUp, ts: 15, value: 500)
    ])
    await store.flush()
    #expect(await store.recent(.cpu, since: 0, limit: 10).map(\.value) == [0.1, 0.2])
    #expect(await store.recent(.netUp, since: 0, limit: 10).count == 1)
}

@Test func unflushedSamplesAreNotOnDisk() async {
    let temp = TempDB()
    defer { withExtendedLifetime(temp) {} }
    let url = temp.url
    let store = HistoryStore(url: url)
    await store.append([.init(series: .cpu, ts: 1, value: 0.5)])
    #expect(await HistoryStore(url: url).recent(.cpu, since: 0, limit: 10).isEmpty)
}

@Test func recentHonoursCutoffAndLimitKeepingNewest() async {
    let temp = TempDB()
    defer { withExtendedLifetime(temp) {} }
    let store = HistoryStore(url: temp.url)
    await store.append((1...10).map { .init(series: .cpu, ts: Double($0), value: Double($0)) })
    await store.flush()
    #expect(await store.recent(.cpu, since: 3, limit: 4).map(\.ts) == [7, 8, 9, 10])
    #expect(await store.recent(.cpu, since: 9, limit: 4).map(\.ts) == [9, 10])
}

@Test func pruneDeletesOlderRows() async {
    let temp = TempDB()
    defer { withExtendedLifetime(temp) {} }
    let store = HistoryStore(url: temp.url)
    await store.append([100, 200, 300].map { .init(series: .memory, ts: $0, value: 1) })
    await store.flush()
    await store.prune(olderThan: 250)
    #expect(await store.recent(.memory, since: 0, limit: 10).map(\.ts) == [300])
}

@Test func corruptFileIsMovedAsideAndStoreStillWorks() async throws {
    let temp = TempDB()
    defer { withExtendedLifetime(temp) {} }
    let url = temp.url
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
    let temp = TempDB()
    defer { withExtendedLifetime(temp) {} }
    // A path beneath a regular file can neither be opened nor recovered.
    let file = temp.url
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
    let temp = TempDB()
    defer { withExtendedLifetime(temp) {} }
    let url = temp.url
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
    let temp = TempDB()
    defer { withExtendedLifetime(temp) {} }
    let store = HistoryStore(url: temp.url)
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
    let temp = TempDB()
    defer { withExtendedLifetime(temp) {} }
    let store = HistoryStore(url: temp.url)
    let now = 10_000.0
    await store.append([.init(series: .cpu, ts: now - 1000, value: 0.5)])
    await store.flush()
    let monitor = Monitor(settings: makeSettings(interval: 2), store: store, now: { now })
    await monitor.restore()
    #expect(monitor.cpuHistory.values.isEmpty)
}

@MainActor @Test func maintenancePrunesAtLaunchAndFlushesOnCadence() async {
    let temp = TempDB()
    defer { withExtendedLifetime(temp) {} }
    let url = temp.url
    let store = HistoryStore(url: url)
    let settings = makeSettings()
    settings.retention = 3600
    await store.append([.init(series: .cpu, ts: 10, value: 1), .init(series: .cpu, ts: 9_000, value: 2)])
    await store.flush()
    let monitor = Monitor(settings: settings, store: store, now: { 10_000 })

    await monitor.historyMaintenance()  // launch prune: cutoff 10_000 - 3600
    await monitor.pruneTask?.value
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

private func rawExec(_ conn: OpaquePointer?, _ sql: String) -> Bool {
    sqlite3_exec(conn, sql, nil, nil, nil) == SQLITE_OK
}

private func quarantined(in directory: URL) throws -> [String] {
    try FileManager.default.contentsOfDirectory(atPath: directory.path).filter { $0.contains(".corrupt-") }.sorted()
}

@Test func lockedValidDatabaseKeepsItsUncheckpointedData() async throws {
    let temp = TempDB()
    defer { withExtendedLifetime(temp) {} }
    _ = await HistoryStore(url: temp.url).isPersistent  // create the schema

    var writer: OpaquePointer?
    #expect(sqlite3_open(temp.url.path, &writer) == SQLITE_OK)
    #expect(rawExec(writer, "PRAGMA wal_autocheckpoint=0"))
    #expect(rawExec(writer, "INSERT INTO samples VALUES ('cpu', 1, 0.5)"))
    #expect(FileManager.default.fileExists(atPath: temp.url.path + "-wal"))
    #expect(rawExec(writer, "BEGIN IMMEDIATE"))

    do {
        let store = HistoryStore(url: temp.url)
        #expect(await store.recent(.cpu, since: 0, limit: 10).map(\.value) == [0.5])
    }
    #expect(try quarantined(in: temp.directory).isEmpty)

    #expect(rawExec(writer, "COMMIT"))
    sqlite3_close(writer)
    #expect(await HistoryStore(url: temp.url).recent(.cpu, since: 0, limit: 10).map(\.value) == [0.5])
}

@Test func exclusivelyLockedDatabaseIsLeftUntouched() async throws {
    let temp = TempDB()
    defer { withExtendedLifetime(temp) {} }
    _ = await HistoryStore(url: temp.url).isPersistent

    var owner: OpaquePointer?
    #expect(sqlite3_open(temp.url.path, &owner) == SQLITE_OK)
    #expect(rawExec(owner, "PRAGMA locking_mode=EXCLUSIVE"))
    #expect(rawExec(owner, "INSERT INTO samples VALUES ('cpu', 1, 0.5)"))

    #expect(await HistoryStore(url: temp.url).isPersistent == false)
    #expect(try quarantined(in: temp.directory).isEmpty)

    sqlite3_close(owner)
    #expect(await HistoryStore(url: temp.url).recent(.cpu, since: 0, limit: 10).map(\.value) == [0.5])
}

@Test func repeatedCorruptionNeverReplacesEarlierQuarantines() async throws {
    let temp = TempDB()
    defer { withExtendedLifetime(temp) {} }
    try FileManager.default.createDirectory(at: temp.directory, withIntermediateDirectories: true)
    for round in ["first", "second"] {
        try Data("not a database \(round)".utf8).write(to: temp.url)
        #expect(await HistoryStore(url: temp.url).isPersistent)
    }
    let contents = try quarantined(in: temp.directory)
        .map { try Data(contentsOf: temp.directory.appending(path: $0)) }
    #expect(contents.contains(Data("not a database first".utf8)))
    #expect(contents.contains(Data("not a database second".utf8)))
}

@Test func corruptDatabaseIsQuarantinedTogetherWithItsWAL() async throws {
    let source = TempDB()
    let temp = TempDB()
    defer { withExtendedLifetime((source, temp)) {} }
    _ = await HistoryStore(url: source.url).isPersistent  // create the schema

    // A real WAL holding committed rows, copied while its writer is still open.
    var writer: OpaquePointer?
    #expect(sqlite3_open(source.url.path, &writer) == SQLITE_OK)
    defer { sqlite3_close(writer) }
    #expect(rawExec(writer, "PRAGMA wal_autocheckpoint=0"))
    #expect(rawExec(writer, "INSERT INTO samples VALUES ('cpu', 1, 0.5)"))
    let wal = try Data(contentsOf: URL(fileURLWithPath: source.url.path + "-wal"))
    #expect(!wal.isEmpty)
    try FileManager.default.createDirectory(at: temp.directory, withIntermediateDirectories: true)
    var main = try Data(contentsOf: source.url)
    main.replaceSubrange(0..<100, with: Data(repeating: 0x5A, count: 100))  // destroy the header
    try main.write(to: temp.url)
    try wal.write(to: URL(fileURLWithPath: temp.url.path + "-wal"))

    #expect(await HistoryStore(url: temp.url).isPersistent)
    let moved = try quarantined(in: temp.directory)
    let movedWAL = try #require(moved.first { $0.hasSuffix("-wal") })
    #expect(try Data(contentsOf: temp.directory.appending(path: movedWAL)) == wal)
    #expect(moved.contains(String(movedWAL.dropLast("-wal".count))))
}

@Test func schemaVersionMismatchIsMovedAside() async throws {
    let temp = TempDB()
    defer { withExtendedLifetime(temp) {} }
    _ = await HistoryStore(url: temp.url).isPersistent
    var conn: OpaquePointer?
    #expect(sqlite3_open(temp.url.path, &conn) == SQLITE_OK)
    #expect(rawExec(conn, "UPDATE meta SET value = '2' WHERE key = 'schema_version'"))
    sqlite3_close(conn)

    #expect(await HistoryStore(url: temp.url).isPersistent)
    #expect(try quarantined(in: temp.directory).contains { !$0.hasSuffix("-wal") && !$0.hasSuffix("-shm") })
}

@Test func missingSchemaVersionIsMovedAside() async throws {
    let temp = TempDB()
    defer { withExtendedLifetime(temp) {} }
    _ = await HistoryStore(url: temp.url).isPersistent
    var conn: OpaquePointer?
    #expect(sqlite3_open(temp.url.path, &conn) == SQLITE_OK)
    #expect(rawExec(conn, "DELETE FROM meta"))
    sqlite3_close(conn)

    #expect(await HistoryStore(url: temp.url).isPersistent)
    #expect(try !quarantined(in: temp.directory).isEmpty)
}

@MainActor @Test func restoreWindowFollowsTheCurrentInterval() async {
    let temp = TempDB()
    defer { withExtendedLifetime(temp) {} }
    let store = HistoryStore(url: temp.url)
    let now = 10_000.0
    // 400 s old: outside the 2 s window (240 s), inside the 5 s window (600 s).
    await store.append([.init(series: .cpu, ts: now - 400, value: 0.7), .init(series: .cpu, ts: now - 100, value: 0.2)])
    await store.flush()

    let fast = Monitor(settings: makeSettings(interval: 2), store: store, now: { now })
    await fast.restore()
    #expect(fast.cpuHistory.values == [0.2])

    let slow = Monitor(settings: makeSettings(interval: 5), store: store, now: { now })
    await slow.restore()
    #expect(slow.cpuHistory.values == [0.7, 0.2])
}

@Test func readOnlyDatabaseIsNotPersistentAndLeftUntouched() async throws {
    let temp = TempDB()
    defer { withExtendedLifetime(temp) {} }
    do {
        let store = HistoryStore(url: temp.url)
        await store.append([.init(series: .cpu, ts: 1, value: 0.5)])
        await store.flush()
    }
    let manager = FileManager.default
    try manager.setAttributes([.posixPermissions: 0o444], ofItemAtPath: temp.url.path)
    let before = try Data(contentsOf: temp.url)

    #expect(await HistoryStore(url: temp.url).isPersistent == false)
    #expect(try Data(contentsOf: temp.url) == before)
    #expect(try manager.attributesOfItem(atPath: temp.url.path)[.posixPermissions] as? Int == 0o444)
    #expect(try quarantined(in: temp.directory).isEmpty)
}

@Test func creatingAStoreDoesNoDatabaseWork() async {
    let temp = TempDB()
    defer { withExtendedLifetime(temp) {} }
    let store = HistoryStore(url: temp.url)  // the app does this on the main actor
    #expect(!FileManager.default.fileExists(atPath: temp.directory.path))
    #expect(await store.isPersistent)
    #expect(FileManager.default.fileExists(atPath: temp.url.path))
}

@MainActor @Test func creatingAStoreOnALockedDatabaseDoesNotWaitForTheLock() async {
    let temp = TempDB()
    defer { withExtendedLifetime(temp) {} }
    _ = await HistoryStore(url: temp.url).isPersistent
    var owner: OpaquePointer?
    #expect(sqlite3_open(temp.url.path, &owner) == SQLITE_OK)
    defer { sqlite3_close(owner) }
    #expect(rawExec(owner, "PRAGMA locking_mode=EXCLUSIVE"))
    #expect(rawExec(owner, "INSERT INTO samples VALUES ('cpu', 1, 0.5)"))

    var store: HistoryStore?
    let elapsed = ContinuousClock().measure { store = HistoryStore(url: temp.url) }
    #expect(elapsed < .seconds(1))  // the busy timeout is 2 s
    #expect(await store?.isPersistent == false)
}

@MainActor @Test func maintenanceDoesNotWaitForThePrune() async {
    let temp = TempDB()
    defer { withExtendedLifetime(temp) {} }
    let store = HistoryStore(url: temp.url)
    _ = await store.isPersistent
    var writer: OpaquePointer?
    #expect(sqlite3_open(temp.url.path, &writer) == SQLITE_OK)
    defer { sqlite3_close(writer) }
    #expect(rawExec(writer, "BEGIN IMMEDIATE"))  // the prune now waits out the 2 s busy timeout
    let monitor = Monitor(settings: makeSettings(), store: store, now: { 10_000 })

    let clock = ContinuousClock()
    let start = clock.now
    await monitor.historyMaintenance()
    #expect(clock.now - start < .seconds(1))
}
