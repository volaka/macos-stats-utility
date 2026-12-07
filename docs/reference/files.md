# Files and commands

## Installed files

| Path | What it is |
|---|---|
| `$(brew --prefix menustats)/MenuStats.app` | The app |
| `$(brew --prefix)/bin/menustats` | A launcher that opens the app |
| `$(brew --prefix)/var/log/menustats.log` | Output of the app when started with `brew services`. Output and errors go to the same file |
| `~/Library/Preferences/com.volaka.menustats.plist` | Saved settings. See [Settings](settings.md#saved-preferences) |

The release zip holds `MenuStats.app` and `LICENSE` side by side.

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

## Building from source

| Command | What it does |
|---|---|
| `just check` | Builds, lints and runs the tests |
| `just run` | Builds the universal app bundle in `build/MenuStats.app` and opens it |
| `just bundle` | Builds the bundle without opening it |
