# Changelog

All notable changes to MenuStats are documented here. The format follows
[Keep a Changelog](https://keepachangelog.com/en/1.1.0/), and the project uses
[Semantic Versioning](https://semver.org/).

## [Unreleased]

## [1.0.1] - 2026-12-07

### Changed
- Menu bar values sit closer to their icons. Each item still keeps a fixed width.

## [1.0.0] - 2026-12-07

### Added
- One menu bar item per metric: CPU, GPU, Memory, Disk and Network, and Battery (off by default,
  offered only on a Mac with a battery). Each shows an icon and a fixed-width live value.
- A popup for each item with a history graph of the last 120 samples, a hover readout and detail rows.
- CPU popup: User, System and Idle, load per core (efficiency and performance cores grouped) and the
  top five processes.
- GPU item and popup, with name, renderer and tiler utilization. Shows `—` where macOS reports nothing.
- Memory popup: App, Wired, Compressed, Cached files, Swap used and memory pressure.
- Disk item and popup: read and write speed, and every mounted volume with a capacity bar.
  External drives appear while connected.
- Network popup: download and upload, interface, local IP address and totals since launch.
- Settings window: choose which items show, and an update interval of 1 s, 2 s or 5 s.
- Graph history survives a restart. It is stored on your Mac and kept for 1 hour, 1 day (default) or
  7 days.
- `MenuStats --version` and `MenuStats --settings`.
- Only one copy of the app runs at a time.
- Homebrew install of a prebuilt universal app: `brew install volaka/tap/menustats`, with
  `brew services` to run at login.
- User documentation site, MIT license and release tooling (`just bump`, `just package`, `just release`).

### Changed
- The single panel is replaced by separate items and popups.
- The code is split into `MenuStatsCore` (readers and calculations, unit tested) and the `MenuStats` app.
- Samples are taken by one timer, and only for items that are shown.
- Every counter calculation is guarded against wrap, reset and zero intervals.
- The history graph holds 120 samples instead of 60.
- Requires macOS 26 or later.

## [0.1.0] - 2026-11-02

### Added
- Initial menu bar app with a single panel showing CPU, memory, network and battery.
