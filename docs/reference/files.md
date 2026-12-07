# Files and commands

## Installed files

| Path | What it is |
|---|---|
| `$(brew --prefix menustats)/MenuStats.app` | The app |
| `$(brew --prefix)/bin/menustats` | A launcher that opens the app |
| `$(brew --prefix)/var/log/menustats.log` | Output of the app when started with `brew services`. Output and errors go to the same file |
| `~/Library/Preferences/com.volaka.menustats.plist` | Saved settings. See [Settings](settings.md#saved-preferences) |

The release zip holds `MenuStats.app` and `LICENSE` side by side.

## Files MenuStats writes

| Path | What it is |
|---|---|
| `~/Library/Application Support/MenuStats/history.sqlite` | Graph history. See [History database](#history-database) |
| `~/Library/Application Support/MenuStats/instance.lock` | An empty file that keeps a second copy from running. The lock ends with the app, so there is nothing to clean up |

## History database

`history.sqlite` is an SQLite database in WAL mode, so `history.sqlite-wal` and `history.sqlite-shm`
may sit next to it. This is schema version 1.

| Table | Columns | Holds |
|---|---|---|
| `samples` | `series TEXT NOT NULL`, `ts REAL NOT NULL`, `value REAL NOT NULL`. Indexed on `(series, ts)` | One row per sample. `ts` is Unix time in seconds |
| `meta` | `key TEXT PRIMARY KEY`, `value TEXT NOT NULL` | `schema_version` = `1` |

| Series | Value | Unit |
|---|---|---|
| `cpu` | Total CPU load | Fraction, 0 to 1 |
| `gpu` | GPU utilization | Fraction, 0 to 1 |
| `memory` | Memory used | Fraction, 0 to 1 |
| `disk.read` | Read speed | Bytes per second |
| `disk.write` | Write speed | Bytes per second |
| `net.down` | Download speed | Bytes per second |
| `net.up` | Upload speed | Bytes per second |
| `battery` | Battery charge | Fraction, 0 to 1 |

Only items that are being sampled add rows.

Samples are written every 30 seconds and when MenuStats quits. At launch the graphs are refilled with
the stored samples that are still inside the graph window, which is 120 times the update interval.

### Size

The file grows with the history period and gets smaller as the interval gets longer. Approximate sizes with
the default items on (CPU, GPU, Memory, Disk and Network), at about 60 bytes per sample including the
index:

| History | 1 s interval | 2 s interval | 5 s interval |
|---|---|---|---|
| 1 hour | 3 MB | 1.5 MB | 0.6 MB |
| 1 day | 38 MB | 19 MB | 8 MB |
| 7 days | 260 MB | 130 MB | 51 MB |

Turning Battery on adds about a seventh. The `-wal` file usually adds a few megabytes. Deleted samples
leave space that new ones reuse, so the file does not get smaller when you choose a shorter period.

If the file is damaged or has another schema version, MenuStats renames it to
`history.sqlite.corrupt-<timestamp>` and starts a new one. If the database cannot be opened or written,
history is kept in memory only.

The history period does not apply to these renamed files. MenuStats never deletes them, so they stay
until you remove them.

To delete the history, quit MenuStats and remove the folder:

```bash
rm -r ~/Library/Application\ Support/MenuStats
```

## Commands

| Command | What it does |
|---|---|
| `menustats` | Opens the app |
| `brew services start volaka/tap/menustats` | Starts the app now and at every login |
| `brew services stop volaka/tap/menustats` | Stops the app and ends the login start |
| `brew services restart volaka/tap/menustats` | Restarts the app |
| `brew services info menustats` | Shows whether the service is running |

## Command-line flags

Run the binary inside the app bundle to use these:

```bash
"$(brew --prefix menustats)/MenuStats.app/Contents/MacOS/MenuStats" --version
```

| Flag | What it does |
|---|---|
| `--version` | Prints `MenuStats <version>` and exits |
| `--settings` | Starts the app and opens the Settings window at launch |

Only one copy of MenuStats runs at a time. If one is already running, a second one prints
`MenuStats is already running.` and exits, so quit the running copy before you use `--settings`.
`--version` works either way.

## Building from source

| Command | What it does |
|---|---|
| `just check` | Builds, lints and runs the tests |
| `just run` | Builds the universal app bundle in `build/MenuStats.app` and opens it |
| `just bundle` | Builds the bundle without opening it |
