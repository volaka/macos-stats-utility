# Persistent graph history Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development. Steps use checkbox (`- [ ]`) syntax.

**Goal:** Persist every graph sample to SQLite with a retention window (default 1 day) and refill the popups' histories from it at launch.

**Architecture:** A `HistoryStore` actor in `MenuStatsCore` owns the SQLite connection (system `SQLite3`), buffers samples, flushes in transactions, prunes by time and loads recent samples. `Monitor` feeds it each sample and restores from it at start. `Settings` gains `retention`. The app flushes on quit and shows a retention picker.

**Tech Stack:** Swift 6, SQLite3 (system), Swift Testing.

**Spec:** `docs/superpowers/specs/2026-12-07-history-persistence-design.md` (addendum to `2026-12-07-menustats-v1-design.md`).

## Global Constraints
- All constraints of the v1.0.0 plan still apply (macOS 26, Swift 6 strict concurrency, no third-party deps, no network, guarded arithmetic, `just check` green).
- DB path `~/Library/Application Support/MenuStats/history.sqlite`; schema v1 exactly as the spec; series names exactly `cpu gpu memory disk.read disk.write net.down net.up battery`.
- No per-sample disk writes; flush every 30 s and on quit; DB work off the main actor.
- Retention values 3600 / 86400 (default) / 604800 under key `historyRetention`.

## Review Focus
1. Corrupt or unreadable DB file → renamed aside, fresh DB, app keeps running (test in Task 14).
2. App off longer than the visible window → popups start empty, no stale data drawn (test in Task 14).
3. Retention lowered from 7 days to 1 hour → next prune deletes older rows (test in Task 14).
4. Interval changed between runs → restore window uses the *current* `historyLength × interval` (test in Task 14).
5. Quit during a pending buffer → buffered samples are written before exit (Task 15 manual check).

---

### Task 14: HistoryStore, Monitor restore, retention setting (core)

**Files:**
- Create: `Sources/MenuStatsCore/HistoryStore.swift`, `Tests/MenuStatsTests/HistoryStoreTests.swift`
- Modify: `Sources/MenuStatsCore/Monitor.swift`, `Settings.swift`, `Tests/MenuStatsTests/{MonitorTests,SettingsTests}.swift`

**Interfaces:**
- Produces:
  - `public enum Series: String, CaseIterable, Sendable { case cpu, gpu, memory, diskRead = "disk.read", diskWrite = "disk.write", netDown = "net.down", netUp = "net.up", battery }`
  - `public struct StoredSample: Equatable, Sendable { series: Series; ts: Double; value: Double }`
  - `public actor HistoryStore { public init(url: URL) /* opens or recovers; never throws */; public static var defaultURL: URL; public func append(_ samples: [StoredSample]); public func flush(); public func prune(olderThan cutoff: Double); public func recent(_ series: Series, since cutoff: Double, limit: Int) -> [StoredSample] /* ascending ts */; public var isPersistent: Bool { get } }`
    - `append` only buffers; `flush` writes the buffer in one transaction (prepared statement reused) and clears it; on error the buffer is dropped.
    - Open: create directory, `PRAGMA journal_mode=WAL`, create tables/index if missing, check `schema_version`; if open/validation fails, rename file to `history.sqlite.corrupt-<unix-ts>` and retry once; if that fails, `isPersistent == false` and all calls are no-ops returning empty.
  - `Settings.retention: Double` (key `historyRetention`, `static let allowedRetentions: [Double] = [3600, 86400, 604800]`, default 86400, invalid → 86400, clamped on set like `interval`).
  - `Monitor.init(..., store: HistoryStore? = nil, now: @escaping @Sendable () -> Double = { Date().timeIntervalSince1970 })`
  - `Monitor.restore() async` — for each series: `recent(series, since: now() - Double(historyLength) * settings.interval, limit: historyLength)` and append values to the matching `History` (cpu→cpuHistory, gpu→gpuHistory, memory→memoryHistory, disk.read/write, net.down/up, battery). Called by `start()` before the first sample.
  - Each `sample(elapsed:)` appends one `StoredSample` per history value it records (same values as the in-memory histories, ts = `now()`), via `Task { await store.append(...) }` batched per tick.
  - `start()` loop also: every 30 s accumulated → `await store.flush()`; at start and every 3600 s → `await store.prune(olderThan: now() - settings.retention)`.
  - `public func flushHistory() async` — flush now (used on quit).

- [ ] **Step 1: Failing tests** (temp dir per test: `FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)`)

```swift
@Test func storeRoundTripsSamplesInTimeOrder() async {
    let store = HistoryStore(url: tempDB())
    await store.append([.init(series: .cpu, ts: 20, value: 0.2), .init(series: .cpu, ts: 10, value: 0.1),
                        .init(series: .netUp, ts: 15, value: 500)])
    await store.flush()
    #expect(await store.recent(.cpu, since: 0, limit: 10).map(\.value) == [0.1, 0.2])
    #expect(await store.recent(.netUp, since: 0, limit: 10).count == 1)
}
@Test func unflushedSamplesAreNotOnDisk() async {
    let url = tempDB(); let store = HistoryStore(url: url)
    await store.append([.init(series: .cpu, ts: 1, value: 0.5)])
    #expect(await HistoryStore(url: url).recent(.cpu, since: 0, limit: 10).isEmpty)
}
@Test func recentHonoursCutoffAndLimitKeepingNewest() async { /* ts 1...10, since 3, limit 4 → ts [7,8,9,10] */ }
@Test func pruneDeletesOlderRows() async {                      // Review Focus 3
    /* rows at ts 100, 200, 300; prune(olderThan: 250) → only 300 remains */
}
@Test func corruptFileIsMovedAsideAndStoreStillWorks() async {  // Review Focus 1
    let url = tempDB(); try! Data("not a database".utf8).write(to: url)
    let store = HistoryStore(url: url)
    #expect(await store.isPersistent)
    let siblings = try! FileManager.default.contentsOfDirectory(atPath: url.deletingLastPathComponent().path)
    #expect(siblings.contains { $0.hasPrefix("history.sqlite.corrupt-") })
}
@Test func schemaMatchesSpec() async { /* open raw sqlite3 on the file: table samples(series,ts,value), meta schema_version = '1' */ }
@MainActor @Test func monitorRestoresRecentSamplesIntoHistories() async { // Review Focus 4
    /* store has cpu values at now-10, now-5 (interval 2 → window 240 s); Monitor(store:, now:).restore() → cpuHistory.values == [a, b] */
}
@MainActor @Test func monitorSkipsSamplesOlderThanWindow() async {        // Review Focus 2
    /* cpu sample at now - 1000 with interval 2 → cpuHistory empty after restore */
}
@MainActor @Test func monitorRecordsSamplesForEveryHistory() async {
    /* FakeReader + store; two samples; flushHistory(); store has cpu, memory, disk.read, disk.write, net.down, net.up rows; gpu only if stats */
}
@MainActor @Test func retentionDefaultsToOneDayAndClamps() { /* default 86400; set 1234 → 86400; set 3600 persists */ }
```

- [ ] **Step 2:** `swift test` → FAIL (compile).
- [ ] **Step 3:** Implement. Add `linkerSettings: [.linkedLibrary("sqlite3")]` to `MenuStatsCore` only if `import SQLite3` doesn't link on its own.
- [ ] **Step 4:** `just check` → pass.
- [ ] **Step 5:** Commit `feat(core): persist graph history in SQLite with retention`.

---

### Task 15: App wiring, retention picker, docs

**Files:**
- Modify: `Sources/MenuStats/App.swift` (create `HistoryStore(url: HistoryStore.defaultURL)`, pass to `Monitor`; `applicationWillTerminate` → flush synchronously-enough: run `await monitor.flushHistory()` inside a `Task` and wait on a semaphore with a 2 s timeout, or `applicationShouldTerminate` returning `.terminateLater` then `reply(toApplicationShouldTerminate: true)` after flush — builder's choice, must not hang quit)
- Modify: `Sources/MenuStats/SettingsView.swift` (section "History": segmented `1 hour · 1 day · 7 days` bound to `settings.retention`, footnote "Graph history is kept on this Mac for this long.")
- Modify docs: `docs/reference/settings.md` (retention), `docs/reference/files.md` (DB path, schema v1 table and series list with units, how to delete it), `docs/explanation/privacy-and-performance.md` (local-only history, write every 30 s), `docs/how-to/update-or-uninstall.md` (remove `~/Library/Application Support/MenuStats` to delete history), `CHANGELOG.md` 1.0.0 Added bullet.

- [ ] **Step 1:** Implement app wiring and Settings section.
- [ ] **Step 2:** `just check` → pass; `.venv/bin/zensical build --clean --strict` → pass.
- [ ] **Step 3: Manual check:** run `.build/debug/MenuStats &` for 70 s, quit it with `kill -TERM` *and* separately via the Quit path (`osascript -e 'tell application id "com.volaka.menustats" to quit'` against the bundle, or document if not possible); `sqlite3 ~/Library/Application\ Support/MenuStats/history.sqlite "select series,count(*) from samples group by series"` shows rows for each series; relaunch with `--open cpu` and capture via `/private/tmp/claude-501/s/092602965914/scratchpad/shots/capwin.sh restore-check` within 3 s — graph already has the earlier data. Report.
- [ ] **Step 4:** Commit `feat(app): history retention setting, flush on quit, docs`.
