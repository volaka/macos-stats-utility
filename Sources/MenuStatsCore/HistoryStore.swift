import Foundation
import SQLite3

public enum Series: String, CaseIterable, Sendable {
    case cpu, gpu, memory
    case diskRead = "disk.read"
    case diskWrite = "disk.write"
    case netDown = "net.down"
    case netUp = "net.up"
    case battery
}

public struct StoredSample: Equatable, Sendable {
    public var series: Series
    /// Unix time in seconds.
    public var ts: Double  // swiftlint:disable:this identifier_name
    public var value: Double

    public init(series: Series, ts: Double, value: Double) {  // swiftlint:disable:this identifier_name
        self.series = series
        self.ts = ts
        self.value = value
    }
}

private let sqliteTransient = unsafeBitCast(-1, to: sqlite3_destructor_type.self)

/// Persists graph samples in SQLite (schema v1). Never throws: when the database cannot be opened
/// even after recovery, `isPersistent` is false and every call is a no-op.
public actor HistoryStore {
    private static let schemaVersion = "1"

    public static var defaultURL: URL {
        URL.applicationSupportDirectory
            .appending(path: "MenuStats", directoryHint: .isDirectory)
            .appending(path: "history.sqlite")
    }

    // The raw handle is private and only touched from actor-isolated methods and deinit (which
    // runs after the last reference is gone), so `nonisolated(unsafe)` is sound here.
    nonisolated(unsafe) private var conn: OpaquePointer?
    private var buffer: [StoredSample] = []

    public var isPersistent: Bool { conn != nil }

    public init(url: URL) {
        conn = Self.open(url)
        if conn == nil {
            Self.moveAside(url)
            conn = Self.open(url)
        }
    }

    deinit {
        if let conn { sqlite3_close(conn) }
    }

    public func append(_ samples: [StoredSample]) {
        guard conn != nil else { return }
        buffer.append(contentsOf: samples)
    }

    public func flush() {
        let pending = buffer
        buffer = []
        guard let conn, !pending.isEmpty else { return }
        guard sqlite3_exec(conn, "BEGIN", nil, nil, nil) == SQLITE_OK else { return }
        var statement: OpaquePointer?
        guard sqlite3_prepare_v2(
            conn, "INSERT INTO samples(series, ts, value) VALUES (?, ?, ?)", -1, &statement, nil) == SQLITE_OK
        else {
            sqlite3_exec(conn, "ROLLBACK", nil, nil, nil)
            return
        }
        defer { sqlite3_finalize(statement) }
        for sample in pending {
            sqlite3_reset(statement)
            sqlite3_bind_text(statement, 1, sample.series.rawValue, -1, sqliteTransient)
            sqlite3_bind_double(statement, 2, sample.ts)
            sqlite3_bind_double(statement, 3, sample.value)
            guard sqlite3_step(statement) == SQLITE_DONE else {
                sqlite3_exec(conn, "ROLLBACK", nil, nil, nil)
                return
            }
        }
        if sqlite3_exec(conn, "COMMIT", nil, nil, nil) != SQLITE_OK {
            sqlite3_exec(conn, "ROLLBACK", nil, nil, nil)
        }
    }

    public func prune(olderThan cutoff: Double) {
        guard let conn else { return }
        var statement: OpaquePointer?
        guard sqlite3_prepare_v2(conn, "DELETE FROM samples WHERE ts < ?", -1, &statement, nil) == SQLITE_OK else {
            return
        }
        defer { sqlite3_finalize(statement) }
        sqlite3_bind_double(statement, 1, cutoff)
        sqlite3_step(statement)
    }

    /// The newest `limit` samples with `ts >= cutoff`, in ascending time order.
    public func recent(_ series: Series, since cutoff: Double, limit: Int) -> [StoredSample] {
        guard let conn else { return [] }
        let sql = "SELECT ts, value FROM samples WHERE series = ? AND ts >= ? ORDER BY ts DESC LIMIT ?"
        var statement: OpaquePointer?
        guard sqlite3_prepare_v2(conn, sql, -1, &statement, nil) == SQLITE_OK else { return [] }
        defer { sqlite3_finalize(statement) }
        sqlite3_bind_text(statement, 1, series.rawValue, -1, sqliteTransient)
        sqlite3_bind_double(statement, 2, cutoff)
        sqlite3_bind_int64(statement, 3, Int64(limit))
        var rows: [StoredSample] = []
        while sqlite3_step(statement) == SQLITE_ROW {
            rows.append(StoredSample(
                series: series, ts: sqlite3_column_double(statement, 0), value: sqlite3_column_double(statement, 1)))
        }
        return rows.reversed()
    }

    // MARK: - Opening

    private static func open(_ url: URL) -> OpaquePointer? {
        try? FileManager.default.createDirectory(
            at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        var handle: OpaquePointer?
        guard sqlite3_open(url.path, &handle) == SQLITE_OK, let handle else {
            sqlite3_close(handle)
            return nil
        }
        let setup = [
            "PRAGMA journal_mode=WAL",
            "CREATE TABLE IF NOT EXISTS samples(series TEXT NOT NULL, ts REAL NOT NULL, value REAL NOT NULL)",
            "CREATE INDEX IF NOT EXISTS samples_series_ts ON samples(series, ts)",
            "CREATE TABLE IF NOT EXISTS meta(key TEXT PRIMARY KEY, value TEXT NOT NULL)",
            "INSERT OR IGNORE INTO meta(key, value) VALUES ('schema_version', '\(schemaVersion)')"
        ]
        for sql in setup where !run(handle, sql) {
            sqlite3_close(handle)
            return nil
        }
        guard readSchemaVersion(handle) == schemaVersion else {
            sqlite3_close(handle)
            return nil
        }
        return handle
    }

    private static func run(_ conn: OpaquePointer, _ sql: String) -> Bool {
        sqlite3_exec(conn, sql, nil, nil, nil) == SQLITE_OK
    }

    private static func readSchemaVersion(_ conn: OpaquePointer) -> String? {
        var statement: OpaquePointer?
        guard sqlite3_prepare_v2(conn, "SELECT value FROM meta WHERE key = 'schema_version'", -1, &statement, nil)
            == SQLITE_OK
        else { return nil }
        defer { sqlite3_finalize(statement) }
        guard sqlite3_step(statement) == SQLITE_ROW, let text = sqlite3_column_text(statement, 0) else { return nil }
        return String(cString: text)
    }

    private static func moveAside(_ url: URL) {
        let manager = FileManager.default
        let stamp = Int(Date().timeIntervalSince1970)
        let target = url.deletingLastPathComponent().appending(path: "\(url.lastPathComponent).corrupt-\(stamp)")
        try? manager.removeItem(at: target)
        try? manager.moveItem(at: url, to: target)
        for suffix in ["-wal", "-shm"] {
            try? manager.removeItem(at: URL(fileURLWithPath: url.path + suffix))
        }
    }
}
