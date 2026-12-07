# MenuStats v1.0.0 — design

Date: 2026-12-07
Status: awaiting approval

## Intent

MenuStats is a small macOS menu bar app for watching system load. Today (call it v0.1.0) it is one
menu bar icon that opens a single panel with CPU, memory, network and battery. The owner wants it to
become a real, installable product in the same family as BrewNotifier and Notekeeper:

- shaped like [exelban/stats](https://github.com/exelban/stats): **one menu bar item per metric**, each
  with its own icon and live number, each opening its own popup with a good, modern graph and numbers;
- far fewer features than stats: CPU, GPU, memory, disk (including external drives while connected)
  and network are the core;
- installable with `brew install volaka/tap/menustats`;
- MIT licensed, versioned **1.0.0**, with user documentation built the same way as the other two repos.

## Goals

1. Separate menu bar items for CPU, GPU, Memory, Disk, Network (and Battery, off by default).
2. Each item opens a popup with a large history graph, the current values and a few detail rows.
3. External drives (SSD/HDD/USB) appear in the Disk popup when mounted and disappear when ejected.
4. A Settings window to turn items on/off and change the update interval.
5. Homebrew install of a prebuilt universal app (no Xcode needed), with `brew services` support.
6. Docs site (zensical, Diátaxis layout, family stylesheet) published to GitHub Pages.
7. `just release X.Y.Z` that tags, publishes the GitHub release with the zip, updates the tap and
   publishes the docs — modelled on BrewNotifier's.

## Non-goals

- Temperatures, fans, sensors, power draw (battery temperature already shown stays).
- Per-process network or disk usage; public IP lookup.
- Alerts/notifications, widgets, themes, localization.
- Notarization, Developer ID signing, Sparkle-style self-update (Homebrew is the update path).
- An in-app "open at login" switch: login start is `brew services`, as in BrewNotifier.
- Eject buttons for external drives.

## Anti-goals (failure even if it works)

- The monitor itself is a noticeable load. Target: under ~1% CPU on Apple Silicon at the default
  interval with every item enabled; no work for hidden popups beyond sampling.
- Needing admin rights, a privileged helper, entitlements prompts or any special permission.
- Any network call. The app stays fully offline.
- A crash on counter wrap/reset, missing hardware (no battery, no GPU stats) or a drive vanishing
  mid-sample. v0.1.0 already had overflow crashes; every subtraction of counters is guarded.

## Constraints

- macOS 26+, Swift 6.2+ with strict concurrency on every target, SwiftUI + Swift Charts, no
  third-party dependencies (as today).
- Ad-hoc signed. Formula installs the app into the Homebrew prefix, so no quarantine attribute.
- Universal binary (arm64 + x86_64).
- Repo: `volaka/macos-stats-utility`; app name **MenuStats**; bundle id `com.volaka.menustats`;
  formula `menustats`; docs at `https://volaka.github.io/macos-stats-utility/`.

## Approaches considered

### Menu bar items
- **A. `NSStatusItem` per metric + `NSPopover` hosting SwiftUI (chosen).** Full control over the
  label (icon + number, stacked two-line network text, room for a mini graph later), and items can be
  added/removed at runtime from Settings. Costs ~100 lines of AppKit glue.
- B. Several SwiftUI `MenuBarExtra` scenes. Less code, but the label is limited to an image + text;
  stacked text needs rasterising views to images every tick, and dynamic insertion is awkward.

Picked A because the label is what people see all day.

### Homebrew distribution
- **A. Prebuilt universal zip attached to the GitHub release, formula installs it (chosen)** —
  like Notekeeper. No Xcode 26 requirement for users; fast install.
- B. Build from source like BrewNotifier. Simpler release, but every user needs Xcode 26.

Picked A because the macOS 26 requirement already narrows the audience; requiring Xcode 26 too would
narrow it much more.

## Design

### Menu bar

One `NSStatusItem` per enabled metric, in this fixed order left to right:
CPU, GPU, Memory, Disk, Network, Battery. Label = SF Symbol + value in monospaced digits.

```
 [cpu] 23%  [gpu] 8%  [memorychip] 61%  [internaldrive] 42%  [↑ 1.2 MB/s / ↓ 340 KB/s]  [battery] 87%
```

| Item    | Symbol (suggested)       | Label value                                   |
|---------|--------------------------|-----------------------------------------------|
| CPU     | `cpu`                    | total usage %                                 |
| GPU     | `gpu` / fallback `cube`  | device utilization %, `—` if unavailable      |
| Memory  | `memorychip`             | used / total as %                             |
| Disk    | `internaldrive`          | startup volume % full                         |
| Network | `network`                | two stacked lines: ↑ upload, ↓ download       |
| Battery | `battery.*` (by level)   | charge %; item absent on Macs without battery |

Label width must not jitter as values change (fixed-width formatting / reserved width).

### Popups

Click toggles an `NSPopover` (transient: closes on outside click). Opening one closes any other.
Common layout, Liquid Glass styling consistent with v0.1.0:

```
┌──────────────────────────────────────┐
│ [cpu] CPU                       23 % │  header: title + big current value
│ ╭────────────────────────────────╮   │
│ │   smooth area graph, gradient  │   │  history graph, ~120pt tall,
│ │   y-axis labels, hover readout │   │  hover shows value + "Ns ago"
│ ╰────────────────────────────────╯   │
│ detail rows (per metric, below)      │
│ ──────────────────────────────────── │
│ [gear] Settings…              Quit   │  footer
└──────────────────────────────────────┘
```

Graph: Swift Charts, `AreaMark` + `LineMark` with Catmull-Rom interpolation, gradient fill, light
y-axis gridlines with unit labels, hidden x-axis. Two-series graphs (network up/down, disk read/write)
share one axis with a small legend. History length: last 2 minutes' worth of samples is a minimum
(builder's call on exact count; v0.1.0 kept 60).

Per-metric detail:

- **CPU:** user / system / idle %; per-core load as a row of small bars (performance and efficiency
  cores labelled if the system reports them); top 5 processes by CPU among those readable without
  privileges (name + %).
- **GPU:** GPU name, utilization graph. Verified on Apple Silicon only; on Intel/AMD Macs `—` is an
  acceptable outcome (my call). Source: IOKit `IOAccelerator` service
  `PerformanceStatistics` → `Device Utilization %` (plus `Renderer`/`Tiler Utilization %` rows when
  present). If no value is found the item shows `—` and the popup says “GPU statistics are not
  available on this Mac.”
- **Memory:** used/total graph (same "Memory Used" definition as today: app + wired + compressed);
  rows for App, Wired, Compressed, Cached files; Swap used (`vm.swapusage`); memory pressure level
  (normal/warning/critical) as a coloured label.
- **Disk:** read/write throughput graph (IOKit `IOBlockStorageDriver` `Statistics`, summed for the
  internal disk; external disks' throughput is a nice-to-have, builder's call); below it one row per
  mounted volume — name, icon (internal vs external/removable), used/total, a capacity bar. Only
  user-visible volumes (`FileManager.mountedVolumeURLs` with `.skipHiddenVolumes`, startup volume
  shown once even though the APFS system/data split exists). The list updates on
  `NSWorkspace.didMountNotification` / `didUnmountNotification` and on every sample.
- **Network:** upload/download graph; current rates; primary interface name (Wi-Fi/Ethernet) and
  local IPv4 address; totals sent/received since app launch. Physical `en*` interfaces only, as
  today, so VPNs are not double counted.
- **Battery:** charge, state (charging / plugged in / on battery), health, cycles, temperature
  (current v0.1.0 card content), charge history graph.

### Settings

A small SwiftUI window (opened from any popup footer; single instance, brought to front):

- a toggle per item (CPU, GPU, Memory, Disk, Network on by default; Battery off by default);
- update interval: 1 s, 2 s (default), 5 s;
- version string and a link to the docs.

At least one item must remain enabled (the last toggle is disabled) so the app never becomes
unreachable. Stored in `UserDefaults`; changes take effect immediately (items appear/disappear,
sampling timer restarts with new interval, histories are kept).

### Sampling

One `@MainActor @Observable` monitor drives a single timer at the chosen interval. Only enabled
metrics are sampled; expensive extras (top processes, per-core, volume list) only while their popup
is open, everything else always so graphs have history when opened. Readers that touch IOKit/mach
live in a non-UI core module and return plain value types.

### Code structure

First implementation task (my call): split the package into `MenuStatsCore` + `MenuStats`, moving the
existing `Stats.swift`, `Format.swift` and the testable parts of `Monitor.swift` into the library, and
point the tests at the library. Battery keeps using the v0.1.0 `AppleSmartBattery` read (temperature
included); no new sensor work.

- `MenuStatsCore` library target: value types, pure calculations (rates, deltas, percent, formatting),
  system readers, `AppVersion.current`. Unit tested.
- `MenuStats` executable target: AppKit status items/popovers, SwiftUI views, settings.
  `MenuStats --version` prints `MenuStats <version>` and exits (used by the formula test).
- `Sources/MenuStats/Info.plist` checked in (version, `LSUIElement`, min OS 26, icon).
- `packaging/AppIcon.icns` generated by `scripts/make-icon.swift` (same approach as BrewNotifier).
- SwiftLint config like BrewNotifier, `swiftlint lint --strict` clean.

Tests cover: every calculation with wrap/reset/zero-interval inputs, IOKit dictionary parsing
(GPU stats, disk stats, battery) from fixture dictionaries, volume classification, formatting, settings
defaults and the "last item can't be disabled" rule.

### Packaging and release

- `scripts/build-app.sh <path/to/MenuStats.app>`: `swift build -c release --arch arm64 --arch x86_64`,
  assemble bundle with Info.plist and icon, ad-hoc `codesign`.
- `justfile` recipes mirroring BrewNotifier: `dev`, `build`, `test`, `lint`, `check`, `bundle`,
  `run`, `clean`, `icon`, `bump X.Y.Z` (Info.plist + `Version.swift`), `package X.Y.Z`
  (zip `MenuStats-X.Y.Z-macos-universal.zip` via `ditto` plus `.sha256`), `release X.Y.Z`.
- `just release X.Y.Z`: same guards as BrewNotifier (on main, clean, equal to origin, versions match,
  CHANGELOG section exists, tag free, `gh` present) → `just check` → package → tag + push →
  `gh release create` with the zip and `.sha256` attached and notes from CHANGELOG → write the tap
  formula via `scripts/update-tap.sh` → commit + push tap → `gh workflow run docs.yml`.
- Tap formula `Formula/menustats.rb`:
  `url` = release zip, `sha256`, `license "MIT"`, `depends_on macos: :tahoe`;
  `install` puts `MenuStats.app` into `prefix` and a `bin/menustats` launcher (`open` the app);
  `service do` runs `opt_prefix/"MenuStats.app/Contents/MacOS/MenuStats"` with logs in `var/log`;
  `caveats` explain `brew services start` and the optional `/Applications` symlink;
  `test` asserts the app exists and `--version` output matches.
  The tap README gets a MenuStats section.
- Release mechanics (my call): BrewNotifier's guards and flow, Notekeeper's prebuilt-zip handling.
  The zip is made with `ditto -c -k --keepParent`, so `MenuStats.app` sits at its top level (same
  layout as Notekeeper). `scripts/update-tap.sh <version> [tap dir]` (modelled on Notekeeper's) reads
  the published `.sha256` and writes `Formula/menustats.rb`; a copy of the formula template lives in
  `packaging/menustats.rb` for review. During implementation the tap repo is not modified.
- Owner prerequisites before the first release: repo public on GitHub, Pages source set to
  “GitHub Actions”.
- **Publishing (tag, push, GitHub release, tap push) is run only after the owner says go.**
  Implementation stops at a locally verified `just package 1.0.0`. The formula is verified with a
  throwaway local tap (owner approved): `brew tap-new` a temporary tap, put the formula there with a
  `file://` URL to the local zip, `brew install`, `brew test`, `brew audit --strict` where it applies,
  then uninstall and `brew untap`, leaving the owner's Homebrew as it was.

### Docs and repo files

- `LICENSE` — MIT, “Copyright (c) 2026 Hasan Can Volaka”.
- `CHANGELOG.md` — Keep a Changelog; `[0.1.0]` describing the existing prototype, `[1.0.0] - <date>`
  describing everything above.
- `README.md` — what it is, install via tap, `brew services`, build from source, link to docs, license.
- `mkdocs.yml`, `requirements-docs.txt` (`zensical==0.1.5`), `docs/stylesheets/family.css` copied
  byte-identical from BrewNotifier, `docs/stylesheets/accent.css` with MenuStats' own accent colour,
  logo, `exclude_docs: superpowers/`, `copyright: !ENV [DOCS_RELEASE_NOTE, ""]`,
  `scripts/docs-release-note.sh` copied.
- Pages, Diátaxis like the siblings:
  - Home (`index.md`): what it does, requirements, install, where to go.
  - Tutorial: install and get your first stats on screen.
  - How-to: choose which items show, change the update interval, run at login (`brew services`),
    see external drives, update or uninstall, troubleshoot (missing items behind the notch, GPU `—`,
    Gatekeeper/ad-hoc signing notes).
  - Reference: menu bar items, popups (every row and what it means), settings, files/defaults keys.
  - Explanation: how each number is measured (memory used definition, why VPN isn't counted, GPU
    source, disk space vs activity), performance/privacy (offline, no permissions).
- Screenshots (owner approved): real screenshots of the menu bar and each popup, captured from the
  running app on the owner's Mac near the end of implementation (screen control allowed for that
  step), saved in `docs/images/`. No placeholders.
- `.github/workflows/ci.yml` (build, test, lint on macos-latest) and `docs.yml` (zensical build
  `--strict`, deploy to Pages on manual dispatch from main) adapted from BrewNotifier.
- `.gitignore` extended (`site/`, `.cache/`, `.venv/`, `build/`, `*.zip`, `MenuStats.app`).
- `mise.toml` with `just`, matching siblings.

## Left to the builder

- Exact SF Symbols, accent colour, icon artwork.
- History length and graph styling details within the description above.
- How top processes are gathered (`proc_listpids`/`proc_pid_rusage` deltas or similar), as long as no
  privileges are needed and cost is only paid while the CPU popup is open.
- Whether external-disk throughput is included.
- File/module layout inside the two targets.

## Process

Implementation is done by Sonnet subagents, task by task, from a written plan; Opus plans and reviews
each task. Work happens on a branch, merged to main when the owner approves.
