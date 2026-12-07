# MenuStats

A macOS menu bar app with live CPU, GPU, memory, disk and network graphs. Each metric has its own menu bar item and opens its own popup.

**[User documentation](https://volaka.github.io/macos-stats-utility/)**: tutorial, how-to guides, reference and explanation.

## Screenshot

<img src="docs/images/menubar.png" width="428" alt="The MenuStats items in the menu bar">

## Features

- **One menu bar item per metric**: CPU, GPU, Memory, Disk and Network, plus Battery (off by default)
- **Popups** with a history graph of the last 120 samples, a hover readout and detail rows
- **CPU**: user, system and idle, load per core and the top five processes
- **GPU**: utilization, renderer and tiler load (shows `—` where macOS reports nothing)
- **Memory**: app, wired, compressed and cached memory, swap and pressure
- **Disk**: read and write speed, and every mounted volume. External drives appear while connected
- **Network**: speed, interface, local IP address and totals since launch (physical interfaces only)
- **Settings**: choose which items show, and update every 1, 2 or 5 seconds
- **Offline and permission-free**: no network calls, no admin rights, no special permissions

See the [CHANGELOG](CHANGELOG.md) for what changed in each release.

## Requirements

- macOS 26 (Tahoe) or later
- [Homebrew](https://brew.sh)

## Install

```bash
brew install volaka/tap/menustats
brew services start volaka/tap/menustats
```

Homebrew installs a prebuilt universal app, so Xcode is not needed. `brew services` also starts it at every login.

## Build from source

You need Swift 6.2 or later and [`just`](https://github.com/casey/just).

```bash
just check   # build, lint and test
just run     # build build/MenuStats.app and open it
```

## Releasing

For maintainers. Before the first release, the GitHub repository must be public and Pages must use
**GitHub Actions** as its source.

`just bump X.Y.Z` sets the version in `Info.plist` and `Version.swift`. Add a `## [X.Y.Z]` section to
`CHANGELOG.md`, merge to `main`, then `just release X.Y.Z` tags, publishes the GitHub release with the
zip, updates the Homebrew tap and starts the docs workflow.

To preview the documentation locally:

```sh
python3 -m venv .venv && .venv/bin/pip install -r requirements-docs.txt
.venv/bin/zensical serve
```

## License

MIT. See [LICENSE](LICENSE).
