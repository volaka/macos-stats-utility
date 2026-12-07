# MenuStats — persistent graph history (addendum to v1.0.0 design)

Date: 2026-12-07 · Status: approved by owner in conversation ("implement A")

## Intent
Graphs should survive an app restart. Samples are kept on disk for a retention period
(default 1 day). Later (not now) an option will launch a local web page that shows a full day
of data for inspection, so the stored data must be complete and its format stable.

## Decisions
- **Popups (option A):** unchanged. They still show the newest `Monitor.historyLength` (120)
  samples. After a restart those slots are refilled from disk instead of starting empty.
- **Storage:** SQLite through the system `SQLite3` module (no third-party dependency), at
  `~/Library/Application Support/MenuStats/history.sqlite`, WAL journal mode.
- **Schema v1** (documented in the docs reference, stable for the future web page):
  - `samples(series TEXT NOT NULL, ts REAL NOT NULL, value REAL NOT NULL)`,
    index on `(series, ts)`. `ts` = Unix time in seconds.
  - `meta(key TEXT PRIMARY KEY, value TEXT NOT NULL)` with `schema_version = 1`.
  - Series names: `cpu`, `gpu`, `memory` (fractions 0…1), `disk.read`, `disk.write`,
    `net.down`, `net.up` (bytes/s), `battery` (charge 0…1). Full resolution, one row per sample.
- **Writes:** samples are buffered in memory and written in one transaction every 30 s and on
  quit. A crash loses at most ~30 s. Database work runs off the main thread.
- **Restore at launch:** per series, load the newest samples no older than
  `historyLength × interval` seconds and append them to the in-memory histories. No gap markers
  (the time the app was off is not drawn); if the app was off longer than the window, graphs
  start empty as today.
- **Retention:** new Settings option — 1 hour / 1 day (default) / 7 days, key
  `historyRetention` (seconds: 3600, 86400, 604800; other values fall back to 1 day). Rows older
  than now − retention are deleted at launch and then hourly.
- **Failure handling:** if the database can't be opened or is corrupt, it is renamed to
  `history.sqlite.corrupt-<timestamp>` and a fresh one is created; if that also fails, the app
  keeps working with in-memory history only. Write errors drop the buffer, never crash.

## Non-goals (now)
- The web page itself; any network server; export.
- Gap rendering in popups; downsampling; range pickers.

## Anti-goals
- Measurable idle CPU or disk cost: no per-sample disk writes, no full-table scans on the
  main thread.
- Data leaving the Mac. The file stays local; docs say where it is and how to delete it.

## Approaches considered
- **SQLite (chosen):** cheap appends, time-range deletes and queries; the future web page can
  query a day by series/time directly.
- JSON/CSV files: whole-file rewrites as data grows, or hand-rolled rotation and parsing; worse
  for a day of 2 s samples (~43k rows per series).
