import Foundation
import SQLite3
import Testing
@testable import MenuStatsCore

@Test func pruneCoversEverySeriesThroughTheIndex() async {
    let temp = TempDB()
    defer { withExtendedLifetime(temp) {} }
    let store = HistoryStore(url: temp.url)
    await store.append(Series.allCases.flatMap { series in
        [StoredSample(series: series, ts: 100, value: 1), StoredSample(series: series, ts: 300, value: 1)]
    })
    await store.flush()
    await store.prune(olderThan: 200)
    for series in Series.allCases {
        #expect(await store.recent(series, since: 0, limit: 10).map(\.ts) == [300])
    }

    var conn: OpaquePointer?
    #expect(sqlite3_open_v2(temp.url.path, &conn, SQLITE_OPEN_READONLY, nil) == SQLITE_OK)
    defer { sqlite3_close(conn) }
    var statement: OpaquePointer?
    #expect(sqlite3_prepare_v2(conn, "EXPLAIN QUERY PLAN " + HistoryStore.pruneSQL, -1, &statement, nil) == SQLITE_OK)
    defer { sqlite3_finalize(statement) }
    #expect(sqlite3_step(statement) == SQLITE_ROW)
    let plan = sqlite3_column_text(statement, 3).map { String(cString: $0) } ?? ""
    #expect(plan.contains("samples_series_ts"), "plan: \(plan)")
}

@MainActor @Test func restoreIgnoresSamplesFromTheFuture() async {
    let temp = TempDB()
    defer { withExtendedLifetime(temp) {} }
    let store = HistoryStore(url: temp.url)
    // Rows written before the clock was set back.
    await store.append([.init(series: .cpu, ts: 9_990, value: 0.1), .init(series: .cpu, ts: 50_000, value: 0.9)])
    await store.flush()
    #expect(await store.recent(.cpu, since: 0, until: 10_000, limit: 10).map(\.value) == [0.1])
    let settings = Settings(defaults: UserDefaults(suiteName: UUID().uuidString)!)
    let monitor = Monitor(settings: settings, store: store, now: { 10_000 })
    await monitor.restore()
    #expect(monitor.cpuHistory.values == [0.1])
}
