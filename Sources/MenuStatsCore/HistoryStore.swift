import Foundation
import OSLog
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

private let logger = Logger(subsystem: "MenuStats", category: "history")
private let sqliteTransient = unsafeBitCast(-1, to: sqlite3_destructor_type.self)

/// Persists graph samples in SQLite (schema v1). Never throws: when the database cannot be opened
/// even after recovery, `isPersistent` is false and every call is a no-op.
///
/// The database is opened by the first call that needs it, on the actor, so creating a store never
/// blocks the caller. Calls made while it opens wait their turn.
public actor HistoryStore {
    private static let schemaVersion = "1"
    private static let busyTimeoutMillis: Int32 = 2000
    /// Per series, so the `(series, ts)` index finds the old rows without scanning the table.
    static let pruneSQL = "DELETE FROM samples WHERE series = ? AND ts < ?"

    public static var defaultURL: URL {
        URL.applicationSupportDirectory
            .appending(path: "MenuStats", directoryHint: .isDirectory)
            .appending(path: "history.sqlite")
    }

    // The raw handle is private and only touched from actor-isolated methods and deinit (which
    // runs after the last reference is gone), so `nonisolated(unsafe)` is sound here.
    nonisolated(unsafe) private var conn: OpaquePointer?
    private var buffer: [StoredSample] = []
    /// Set until the one attempt to open it.
    private var unopened: URL?

    public var isPersistent: Bool { connection() != nil }

    public init(url: URL) {
        unopened = url
    }

    private func connection() -> OpaquePointer? {
        guard let url = unopened else { return conn }
        unopened = nil
        switch Self.open(url) {
        case .opened(let handle):
            conn = handle
        case .failed:
            conn = nil
        case .corrupt:
            if Self.moveAside(url), case .opened(let handle) = Self.open(url) { conn = handle }
        }
        return conn
    }

    deinit {
        if let conn { sqlite3_close(conn) }
    }

    public func append(_ samples: [StoredSample]) {
        guard connection() != nil else { return }
        buffer.append(contentsOf: samples)
    }

    public func flush() {
        let pending = buffer
        buffer = []
        guard !pending.isEmpty, let conn = connection() else { return }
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
            guard sqlite3_bind_text(statement, 1, sample.series.rawValue, -1, sqliteTransient) == SQLITE_OK,
                sqlite3_bind_double(statement, 2, sample.ts) == SQLITE_OK,
                sqlite3_bind_double(statement, 3, sample.value) == SQLITE_OK,
                sqlite3_step(statement) == SQLITE_DONE
            else {
                sqlite3_exec(conn, "ROLLBACK", nil, nil, nil)
                return
            }
        }
        if sqlite3_exec(conn, "COMMIT", nil, nil, nil) != SQLITE_OK {
            sqlite3_exec(conn, "ROLLBACK", nil, nil, nil)
        }
    }

    public func prune(olderThan cutoff: Double) {
        guard let conn = connection() else { return }
        // IMMEDIATE takes the write lock up front, where the busy timeout applies.
        var code = sqlite3_exec(conn, "BEGIN IMMEDIATE", nil, nil, nil)
        if code == SQLITE_OK {
            code = delete(olderThan: cutoff, conn)
            if code == SQLITE_OK { code = sqlite3_exec(conn, "COMMIT", nil, nil, nil) }
            if code != SQLITE_OK { sqlite3_exec(conn, "ROLLBACK", nil, nil, nil) }
        }
        // The next hourly pass retries.
        if code != SQLITE_OK { logger.error("History prune failed with SQLite code \(code)") }
    }

    private func delete(olderThan cutoff: Double, _ conn: OpaquePointer) -> Int32 {
        var statement: OpaquePointer?
        let prepared = sqlite3_prepare_v2(conn, Self.pruneSQL, -1, &statement, nil)
        guard prepared == SQLITE_OK else { return prepared }
        defer { sqlite3_finalize(statement) }
        for series in Series.allCases {
            sqlite3_reset(statement)
            guard sqlite3_bind_text(statement, 1, series.rawValue, -1, sqliteTransient) == SQLITE_OK,
                sqlite3_bind_double(statement, 2, cutoff) == SQLITE_OK
            else { return SQLITE_ERROR }
            let code = sqlite3_step(statement)
            if code != SQLITE_DONE { return code }
        }
        return SQLITE_OK
    }

    /// The newest `limit` samples with `cutoff <= ts <= now`, in ascending time order. Rows later
    /// than `now` were written before the clock was set back.
    public func recent(
        _ series: Series, since cutoff: Double, until now: Double = .greatestFiniteMagnitude, limit: Int
    ) -> [StoredSample] {
        guard let conn = connection() else { return [] }
        let sql = "SELECT ts, value FROM samples WHERE series = ? AND ts >= ? AND ts <= ? ORDER BY ts DESC LIMIT ?"
        var statement: OpaquePointer?
        guard sqlite3_prepare_v2(conn, sql, -1, &statement, nil) == SQLITE_OK else { return [] }
        defer { sqlite3_finalize(statement) }
        guard sqlite3_bind_text(statement, 1, series.rawValue, -1, sqliteTransient) == SQLITE_OK,
            sqlite3_bind_double(statement, 2, cutoff) == SQLITE_OK,
            sqlite3_bind_double(statement, 3, now) == SQLITE_OK,
            sqlite3_bind_int64(statement, 4, Int64(limit)) == SQLITE_OK
        else { return [] }
        var rows: [StoredSample] = []
        while sqlite3_step(statement) == SQLITE_ROW {
            rows.append(StoredSample(
                series: series, ts: sqlite3_column_double(statement, 0), value: sqlite3_column_double(statement, 1)))
        }
        return rows.reversed()
    }

    // MARK: - Opening

    private enum OpenResult {
        case opened(OpaquePointer)
        /// The file is not a usable MenuStats database (not a database, corrupt, wrong schema).
        case corrupt
        /// Transient or environmental failure (busy, locked, disk full, permissions): leave the file alone.
        case failed
    }

    private static func isCorruption(_ code: Int32) -> Bool {
        let primary = code & 0xFF
        return primary == SQLITE_NOTADB || primary == SQLITE_CORRUPT
    }

    private static func isLocked(_ code: Int32) -> Bool {
        let primary = code & 0xFF
        return primary == SQLITE_BUSY || primary == SQLITE_LOCKED
    }

    private static func open(_ url: URL) -> OpenResult {
        do {
            try FileManager.default.createDirectory(
                at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        } catch {
            return .failed
        }
        // Closing a writable connection checkpoints the WAL into the main file, which would alter a
        // damaged database before it is set aside. So look for damage through a read-only one first.
        if FileManager.default.fileExists(atPath: url.path) {
            switch probe(url) {
            case .corrupt: return .corrupt
            case .error(let code) where isLocked(code): return .failed
            default: break
            }
        }
        return openWritable(url)
    }

    private static func openWritable(_ url: URL) -> OpenResult {
        var handle: OpaquePointer?
        guard sqlite3_open(url.path, &handle) == SQLITE_OK, let handle else {
            sqlite3_close(handle)
            return .failed
        }
        sqlite3_busy_timeout(handle, busyTimeoutMillis)
        func fail(_ code: Int32) -> OpenResult {
            sqlite3_close(handle)
            return isCorruption(code) ? .corrupt : .failed
        }
        // sqlite3_open silently falls back to read-only (file permissions): every write would fail.
        if sqlite3_db_readonly(handle, "main") == 1 { return fail(SQLITE_READONLY) }
        let journal = sqlite3_exec(handle, "PRAGMA journal_mode=WAL", nil, nil, nil)
        if journal != SQLITE_OK { return fail(journal) }
        var state = inspect(handle)
        if case .empty = state {
            // One transaction, so tables never exist without their schema_version row.
            let code = sqlite3_exec(handle, createSchema, nil, nil, nil)
            if code != SQLITE_OK { return fail(code) }
            state = inspect(handle)
        }
        switch state {
        case .valid: return .opened(handle)
        case .error(let code): return fail(code)
        case .corrupt, .empty: return fail(SQLITE_CORRUPT)
        }
    }

    private static let createSchema = """
        BEGIN IMMEDIATE;
        CREATE TABLE IF NOT EXISTS samples(series TEXT NOT NULL, ts REAL NOT NULL, value REAL NOT NULL);
        CREATE INDEX IF NOT EXISTS samples_series_ts ON samples(series, ts);
        CREATE TABLE IF NOT EXISTS meta(key TEXT PRIMARY KEY, value TEXT NOT NULL);
        INSERT OR IGNORE INTO meta(key, value) VALUES ('schema_version', '\(schemaVersion)');
        COMMIT;
        """

    private enum Contents {
        case empty
        case valid
        /// Damaged, or has tables but a missing or different `schema_version`.
        case corrupt
        case error(Int32)
    }

    private static func probe(_ url: URL) -> Contents {
        var handle: OpaquePointer?
        defer { sqlite3_close(handle) }
        let code = sqlite3_open_v2(url.path, &handle, SQLITE_OPEN_READONLY, nil)
        guard code == SQLITE_OK, let handle else { return .error(code) }
        sqlite3_busy_timeout(handle, busyTimeoutMillis)
        return inspect(handle)
    }

    private static func inspect(_ conn: OpaquePointer) -> Contents {
        let (tableCode, tables) = firstText(conn, "SELECT count(*) FROM sqlite_master")
        guard tableCode == SQLITE_ROW else {
            return isCorruption(tableCode) ? .corrupt : .error(tableCode)
        }
        if tables == "0" { return .empty }
        let (code, version) = firstText(conn, "SELECT value FROM meta WHERE key = 'schema_version'")
        switch code & 0xFF {
        case SQLITE_ROW: return version == schemaVersion ? .valid : .corrupt
        // No row, or no usable `meta` table.
        case SQLITE_DONE, SQLITE_ERROR: return .corrupt
        default: return isCorruption(code) ? .corrupt : .error(code)
        }
    }

    /// Result code of the first step (or of a failed prepare) and the first column's text.
    private static func firstText(_ conn: OpaquePointer, _ sql: String) -> (Int32, String?) {
        var statement: OpaquePointer?
        let prepared = sqlite3_prepare_v2(conn, sql, -1, &statement, nil)
        guard prepared == SQLITE_OK else { return (prepared, nil) }
        defer { sqlite3_finalize(statement) }
        let code = sqlite3_step(statement)
        guard code == SQLITE_ROW else { return (code, nil) }
        return (code, sqlite3_column_text(statement, 0).map { String(cString: $0) })
    }

    /// Renames the database and its WAL/SHM sidecars to `<name>.corrupt-<unix-ts>[-n]`, never replacing
    /// an earlier quarantined file. Returns false if the main file could not be moved.
    private static func moveAside(_ url: URL) -> Bool {
        let manager = FileManager.default
        let stamp = Int(Date().timeIntervalSince1970)
        let directory = url.deletingLastPathComponent()
        var name = "\(url.lastPathComponent).corrupt-\(stamp)"
        var counter = 1
        func isTaken(_ name: String) -> Bool {
            ["", "-wal", "-shm"].contains { manager.fileExists(atPath: directory.appending(path: name + $0).path) }
        }
        while isTaken(name) {
            name = "\(url.lastPathComponent).corrupt-\(stamp)-\(counter)"
            counter += 1
        }
        guard (try? manager.moveItem(at: url, to: directory.appending(path: name))) != nil else { return false }
        for sidecar in ["-wal", "-shm"] {
            let source = URL(fileURLWithPath: url.path + sidecar)
            if manager.fileExists(atPath: source.path) {
                try? manager.moveItem(at: source, to: directory.appending(path: name + sidecar))
            }
        }
        return true
    }
}
