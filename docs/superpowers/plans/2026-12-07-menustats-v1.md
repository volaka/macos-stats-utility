# MenuStats v1.0.0 Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Turn the single-panel MenuStats prototype into a v1.0.0 menu bar app with one status item per metric (CPU, GPU, Memory, Disk, Network, Battery), rich popups, settings, Homebrew packaging, MIT license and a docs site.

**Architecture:** A `MenuStatsCore` library holds value types, pure calculations, system readers (mach/IOKit/sysctl/SystemConfiguration), `Settings` and the `Monitor` sampler, all unit tested with an injectable `SystemReading`. The `MenuStats` executable is AppKit glue (`NSStatusItem` + `NSPopover`) hosting SwiftUI views with Swift Charts. Packaging/release follows BrewNotifier (guards, `just`) and Notekeeper (prebuilt universal zip + `.sha256`, `update-tap.sh`).

**Tech Stack:** Swift 6.2+ (language mode 6), SwiftUI, Swift Charts, AppKit, IOKit, SystemConfiguration, Swift Testing, SwiftLint, just, zensical, GitHub Actions, Homebrew.

**Spec:** `docs/superpowers/specs/2026-12-07-menustats-v1-design.md` (read it before starting any task).

## Global Constraints

- macOS 26+ (`platforms: [.macOS(.v26)]`, `LSMinimumSystemVersion` 26.0); swift-tools-version 6.2; Swift 6 language mode (complete strict concurrency) on every target.
- No third-party dependencies. No network calls. No privileges, entitlements or permission prompts.
- App name `MenuStats`; bundle id `com.volaka.menustats`; formula `menustats`; repo `volaka/macos-stats-utility`; docs `https://volaka.github.io/macos-stats-utility/`.
- Release zip name: `MenuStats-<version>-macos-universal.zip`, `MenuStats.app` at its top level, plus `<zip>.sha256`.
- Universal binary (arm64 + x86_64), ad-hoc signed.
- Every counter subtraction is guarded (wrap/reset → 0, never trap).
- `swift test` and `swiftlint lint --strict` pass at the end of every task.
- Never tag, push, create GitHub releases or push to the tap repo (`../homebrew-tap`). Publishing happens only when the owner says go.
- Commits end with `Co-Authored-By: Claude Opus 5.5 <noreply@anthropic.com>`. Work on branch `feat/v1.0.0`.

## Review Focus

1. **Desktop Mac with only Battery enabled** → the app would have no visible item. Expected: "last item can't be disabled" counts only *available* metrics; Battery is unavailable without a battery. Test in Task 4.
2. **External drive ejected mid-sample** (capacity values missing, or disk byte totals drop) → no crash, the volume is just skipped and the disk rate reads 0 for that tick. Tests in Tasks 3 and 5.
3. **Interval changed from 5 s to 1 s while running** → the next rate uses measured elapsed time, not the configured interval; histories are kept. Test in Task 5.
4. **Process exits or PID is reused between samples** → no negative or absurd CPU% in the top-processes list. Test in Task 2.
5. **Machine without GPU statistics (Intel/AMD, VMs)** → GPU item shows `—`, popup shows the "not available" message, never crashes. Tests in Task 3 and Task 5.

---

## File Structure

```
Package.swift                         MenuStatsCore lib, MenuStats exe, MenuStatsTests
Sources/MenuStatsCore/
  Version.swift                       AppVersion.current
  Metric.swift                        Metric enum (order, titles, symbols)
  History.swift                       History ring buffer (moved)
  Format.swift                        formatting (moved + additions)
  CPU.swift                           CPU ticks, loads, per-core, core layout readers
  Processes.swift                     top-process calculation + reader
  Memory.swift                        pages, breakdown, swap, pressure
  GPU.swift                           IOAccelerator stats parse + reader
  Disk.swift                          disk byte stats, volumes
  Network.swift                       byte counters, primary interface details
  Battery.swift                       battery parse + reader (moved)
  Rates.swift                         Stats.rate (moved)
  Settings.swift                      Settings (UserDefaults)
  SystemReading.swift                 protocol + LiveSystemReader
  Monitor.swift                       sampler
Sources/MenuStats/
  App.swift                           @main, --version, AppDelegate
  Info.plist
  StatusBarController.swift           NSStatusItem/NSPopover per metric
  MenuBarLabel.swift                  SwiftUI label views
  Popups/PopupScaffold.swift, HistoryChart.swift, CPUPopup.swift, GPUPopup.swift,
  Popups/MemoryPopup.swift, DiskPopup.swift, NetworkPopup.swift, BatteryPopup.swift
  SettingsView.swift                  settings window content + window controller
Tests/MenuStatsTests/                 one file per core file
scripts/build-app.sh, make-icon.swift, update-tap.sh, docs-release-note.sh
packaging/AppIcon.icns, packaging/menustats.rb
justfile, mise.toml, .swiftlint.yml, .gitignore, LICENSE, README.md, CHANGELOG.md
mkdocs.yml, requirements-docs.txt, docs/**, .github/workflows/{ci,docs}.yml
```

Delete: `Sources/MenuStats/{Format,Stats,Monitor,MenuStatsApp}.swift`, `scripts/bundle.sh` (replaced).

---

### Task 1: Split into MenuStatsCore + app shell, version, lint

**Files:**
- Modify: `Package.swift`
- Create: `Sources/MenuStatsCore/{Version,History,Format,CPU,Memory,Network,Battery,Rates}.swift` (move existing code from `Stats.swift`/`Format.swift`, make API `public`; keep the `enum Stats` namespace via `extension Stats` per file)
- Create: `Sources/MenuStats/App.swift`, `Sources/MenuStats/Info.plist`, `.swiftlint.yml`
- Delete: `Sources/MenuStats/Stats.swift`, `Format.swift`, `Monitor.swift`, `MenuStatsApp.swift`
- Test: `Tests/MenuStatsTests/*` (switch to `@testable import MenuStatsCore`)

**Interfaces:**
- Produces: `public enum AppVersion { public static let current = "0.1.0" }`; `public enum Stats` namespace; all existing types (`CPUTicks`, `MemoryPages`, `NetBytes`, `Battery`, `History`, `Format`) public with public memberwise inits.
- Temporarily the app keeps the v0.1.0 single panel working (port `MenuStatsApp.swift` + its `Monitor` into the exe target as-is) so every commit runs; Task 6 replaces it.

- [ ] **Step 1:** Rewrite `Package.swift`: tools 6.2, `.macOS(.v26)`, targets `MenuStatsCore` (library), `MenuStats` (executable, depends on core, `exclude: ["Info.plist"]`), `MenuStatsTests` (depends on core only).
- [ ] **Step 2:** Move code; change test imports; add test:

```swift
@Test func versionIsSemantic() {
    #expect(AppVersion.current.split(separator: ".").count == 3)
}
```

- [ ] **Step 3:** `App.swift`: `@main enum Main { static func main() }` — if `CommandLine.arguments.dropFirst().contains("--version")` print `"MenuStats \(version)"` (version = `Bundle.main` `CFBundleShortVersionString` ?? `AppVersion.current`) and `exit(0)`; else run the SwiftUI app.
- [ ] **Step 4:** `Info.plist` like BrewNotifier's (keys: CFBundleExecutable `MenuStats`, CFBundleIconFile `AppIcon`, CFBundleIdentifier `com.volaka.menustats`, CFBundleName `MenuStats`, CFBundlePackageType APPL, CFBundleShortVersionString `0.1.0`, CFBundleVersion `1`, LSMinimumSystemVersion `26.0`, LSUIElement true, NSHumanReadableCopyright `Copyright © 2026 Hasan Can Volaka. Licensed under the MIT License.`, NSPrincipalClass NSApplication).
- [ ] **Step 5:** Copy `.swiftlint.yml` from `../macos-homebrew-plugin/.swiftlint.yml`.
- [ ] **Step 6:** Run `swift build && swift test && swiftlint lint --strict` → all pass; `swift run MenuStats --version` → `MenuStats 0.1.0`.
- [ ] **Step 7:** Commit `refactor: split MenuStatsCore library from app`.

---

### Task 2: CPU details and top processes (core)

**Files:**
- Modify: `Sources/MenuStatsCore/CPU.swift`
- Create: `Sources/MenuStatsCore/Processes.swift`
- Test: `Tests/MenuStatsTests/CPUTests.swift`, `ProcessesTests.swift`

**Interfaces:**
- Produces:
  - `public struct CPUTicks: Equatable, Sendable { user, system, idle, nice: UInt64; var busy: UInt64 { user+system+nice }; var total: UInt64 { busy+idle } }` (replaces `busy/total` stored fields; update old tests).
  - `public struct CPULoad: Equatable, Sendable { total, user, system, idle: Double; static let zero }`
  - `Stats.cpuLoad(from: CPUTicks, to: CPUTicks) -> CPULoad` (replaces `cpuUsage`; `user` includes nice).
  - `Stats.readCPUTicks() -> CPUTicks?`, `Stats.readCoreTicks() -> [CPUTicks]` (`host_processor_info`, deallocate with `vm_deallocate`).
  - `Stats.coreLoads(from: [CPUTicks], to: [CPUTicks]) -> [Double]` (each = `cpuLoad(...).total`; count mismatch → `[]`).
  - `public struct CoreLayout: Equatable, Sendable { performance: Int; efficiency: Int }`, `Stats.readCoreLayout() -> CoreLayout?` (sysctl `hw.perflevel0.logicalcpu` / `hw.perflevel1.logicalcpu`; nil when absent). Cores are ordered efficiency-first on Apple Silicon by `host_processor_info` — builder verifies on this Mac and documents in a comment.
  - `public struct ProcessCPU: Equatable, Sendable, Identifiable { pid: Int32; name: String; usage: Double /* fraction of one core */; id = pid }`
  - `public struct ProcessTimes: Sendable { name: String; cpuNanos: UInt64 }`
  - `Stats.topProcesses(previous: [Int32: ProcessTimes], current: [Int32: ProcessTimes], elapsedNanos: UInt64, limit: Int = 5) -> [ProcessCPU]`
  - `Stats.readProcessTimes() -> [Int32: ProcessTimes]` (`proc_listallpids` + `proc_pid_rusage(RUSAGE_INFO_V4)` `ri_user_time + ri_system_time`, converted with `mach_timebase_info`; name via `proc_name`; skip PIDs that fail — no privileges).

- [ ] **Step 1: Failing tests**

```swift
@Test func cpuLoadSplitsUserAndSystem() {
    let old = CPUTicks(user: 100, system: 50, idle: 800, nice: 50)
    let new = CPUTicks(user: 120, system: 60, idle: 870, nice: 50)
    let load = Stats.cpuLoad(from: old, to: new)
    #expect(load.total == 0.3); #expect(load.user == 0.2); #expect(load.system == 0.1); #expect(load.idle == 0.7)
}
@Test func cpuLoadIsZeroWhenCountersWrap() {
    #expect(Stats.cpuLoad(from: CPUTicks(user: 100, system: 0, idle: 900, nice: 0),
                          to: CPUTicks(user: 50, system: 0, idle: 1_000, nice: 0)) == .zero)
}
@Test func coreLoadsAreEmptyWhenCoreCountChanges() {
    let tick = CPUTicks(user: 1, system: 1, idle: 1, nice: 0)
    #expect(Stats.coreLoads(from: [tick], to: [tick, tick]).isEmpty)
}
@Test func readCoreTicksMatchesProcessorCount() {
    #expect(Stats.readCoreTicks().count == ProcessInfo.processInfo.processorCount)
}
@Test func topProcessesRankByCPUShare() {
    let prev: [Int32: ProcessTimes] = [1: .init(name: "a", cpuNanos: 0), 2: .init(name: "b", cpuNanos: 0)]
    let cur: [Int32: ProcessTimes] = [1: .init(name: "a", cpuNanos: 500_000_000), 2: .init(name: "b", cpuNanos: 1_500_000_000)]
    let top = Stats.topProcesses(previous: prev, current: cur, elapsedNanos: 1_000_000_000, limit: 1)
    #expect(top == [ProcessCPU(pid: 2, name: "b", usage: 1.5)])
}
@Test func topProcessesSkipNewExitedAndReusedPIDs() {   // Review Focus 4
    let prev: [Int32: ProcessTimes] = [1: .init(name: "a", cpuNanos: 900), 3: .init(name: "gone", cpuNanos: 5)]
    let cur: [Int32: ProcessTimes] = [1: .init(name: "a", cpuNanos: 100), 2: .init(name: "new", cpuNanos: 50)]
    #expect(Stats.topProcesses(previous: prev, current: cur, elapsedNanos: 1_000).isEmpty)
}
@Test func topProcessesIsEmptyForZeroElapsed() { /* elapsedNanos: 0 → [] */ }
@Test func readProcessTimesIncludesThisProcess() {
    #expect(Stats.readProcessTimes()[getpid()] != nil)
}
```

- [ ] **Step 2:** `swift test` → new tests FAIL to compile.
- [ ] **Step 3:** Implement the interfaces above. Reused PID = cpuNanos decreased or name changed → skip. Zero-usage processes excluded.
- [ ] **Step 4:** `swift test` → PASS; lint clean.
- [ ] **Step 5:** Commit `feat(core): CPU user/system split, per-core loads, top processes`.

---

### Task 3: Memory, GPU, Disk, Network details (core)

**Files:**
- Modify: `Sources/MenuStatsCore/Memory.swift`, `Network.swift`
- Create: `Sources/MenuStatsCore/GPU.swift`, `Disk.swift`
- Test: `Tests/MenuStatsTests/{Memory,GPU,Disk,Network}Tests.swift`

**Interfaces:**
- Produces:
  - `MemoryPages` gains `external: UInt64` (file-backed, `external_page_count`).
  - `public struct MemoryBreakdown: Equatable, Sendable { app, wired, compressed, cached, used: UInt64 }`; `Stats.memoryBreakdown(_ pages: MemoryPages, pageSize: UInt64) -> MemoryBreakdown` (`app = internal − purgeable` floored at 0; `cached = external + purgeable`; `used = app + wired + compressed`, same as existing `memoryUsed`, which is kept).
  - `public struct Swap: Equatable, Sendable { used, total: UInt64 }`; `Stats.readSwap() -> Swap?` (sysctl `vm.swapusage`, `xsw_usage`).
  - `public enum MemoryPressure: Sendable { case normal, warning, critical }`; `Stats.memoryPressure(level: Int32) -> MemoryPressure` (1→normal, 2→warning, 4→critical, else normal); `Stats.readMemoryPressure() -> MemoryPressure` (sysctl `kern.memorystatus_vm_pressure_level`).
  - `public struct GPUStats: Equatable, Sendable { utilization: Double; renderer: Double?; tiler: Double? }` (fractions 0…1).
  - `Stats.gpuStats(from performanceStatistics: [String: Any]) -> GPUStats?` (keys `"Device Utilization %"` required, `"Renderer Utilization %"`, `"Tiler Utilization %"` optional; Int or Double; clamp 0…100; /100).
  - `public struct GPUReading: Equatable, Sendable { name: String; stats: GPUStats? }`; `Stats.readGPU() -> GPUReading?` (iterate `IOServiceMatching("IOAccelerator")`, first with parsable `PerformanceStatistics`; name from the service's `"model"` property (String or Data), else `"GPU"`; nil if no accelerator at all).
  - `public struct DiskBytes: Equatable, Sendable { read, written: UInt64 }`; `Stats.diskBytes(from statistics: [String: Any]) -> DiskBytes?` (keys `"Bytes (Read)"`, `"Bytes (Write)"`); `Stats.readDiskBytes() -> DiskBytes` (sum of internal `IOBlockStorageDriver` `Statistics`; how "internal" is detected is the builder's call — e.g. parent device `Protocol Characteristics` → `Physical Interconnect Location == "Internal"`).
  - `public struct Volume: Equatable, Sendable, Identifiable { name: String; path: String; total: UInt64; available: UInt64; isInternal: Bool; isRemovable: Bool; isStartup: Bool; var used: UInt64; var fraction: Double; var id: String { path } }`
  - `Stats.volume(path: String, values: URLResourceValues) -> Volume?` (nil when name/total missing or total == 0 — Review Focus 2); available from `volumeAvailableCapacityForImportantUsage`, falling back to `volumeAvailableCapacity`.
  - `Stats.visibleVolumes(_ volumes: [Volume]) -> [Volume]` (drop paths under `/System/Volumes/`; startup first, then internal, then others, each by name).
  - `Stats.readVolumes() -> [Volume]` (`FileManager.mountedVolumeURLs(includingResourceValuesForKeys:options: [.skipHiddenVolumes])`).
  - `public struct NetworkDetails: Equatable, Sendable { displayName: String; bsdName: String; ipv4: String? }`; `Stats.readNetworkDetails() -> NetworkDetails?` (SystemConfiguration `SCDynamicStoreCopyValue` `State:/Network/Global/IPv4` → `PrimaryInterface`; display name from `SCNetworkInterfaceCopyAll` matching BSD name; IPv4 from `getifaddrs`). Local only, no network calls.

- [ ] **Step 1: Failing tests**

```swift
@Test func memoryBreakdownMatchesActivityMonitor() {
    let b = Stats.memoryBreakdown(MemoryPages(internal: 1_000, purgeable: 100, wired: 200, compressed: 50, external: 300), pageSize: 10)
    #expect(b == MemoryBreakdown(app: 9_000, wired: 2_000, compressed: 500, cached: 4_000, used: 11_500))
}
@Test func memoryPressureLevels() {
    #expect(Stats.memoryPressure(level: 1) == .normal); #expect(Stats.memoryPressure(level: 2) == .warning)
    #expect(Stats.memoryPressure(level: 4) == .critical); #expect(Stats.memoryPressure(level: 0) == .normal)
}
@Test func readSwapReturnsValue() { #expect(Stats.readSwap() != nil) }
@Test func gpuStatsParsePercentages() {
    let s = Stats.gpuStats(from: ["Device Utilization %": 42, "Renderer Utilization %": 40, "Tiler Utilization %": 12.5])
    #expect(s == GPUStats(utilization: 0.42, renderer: 0.40, tiler: 0.125))
}
@Test func gpuStatsClampAndRequireDeviceUtilization() {        // Review Focus 5
    #expect(Stats.gpuStats(from: ["Device Utilization %": 140])?.utilization == 1)
    #expect(Stats.gpuStats(from: ["Renderer Utilization %": 10]) == nil)
    #expect(Stats.gpuStats(from: [:]) == nil)
}
@Test func diskBytesParseStatistics() {
    #expect(Stats.diskBytes(from: ["Bytes (Read)": 10, "Bytes (Write)": 20]) == DiskBytes(read: 10, written: 20))
    #expect(Stats.diskBytes(from: [:]) == nil)
}
@Test func volumeIsNilWhenCapacityMissing() {                    // Review Focus 2
    var values = URLResourceValues(); values.volumeName = "USB"   // via a test helper if setters are unavailable
    #expect(Stats.volume(path: "/Volumes/USB", values: values) == nil)
}
@Test func visibleVolumesHideSystemAndSortStartupFirst() {
    func v(_ name: String, _ path: String, internal: Bool, startup: Bool = false) -> Volume {
        Volume(name: name, path: path, total: 100, available: 40, isInternal: internal, isRemovable: !internal, isStartup: startup)
    }
    let result = Stats.visibleVolumes([v("USB", "/Volumes/USB", internal: false), v("Data", "/System/Volumes/Data", internal: true),
                                        v("Macintosh HD", "/", internal: true, startup: true)])
    #expect(result.map(\.name) == ["Macintosh HD", "USB"])
    #expect(result[0].used == 60); #expect(result[0].fraction == 0.6)
}
@Test func readVolumesIncludesStartupVolume() { #expect(Stats.readVolumes().contains { $0.isStartup }) }
@Test func readDiskBytesIsNonZeroOnThisMac() { #expect(Stats.readDiskBytes().read > 0) }
@Test func readGPUOnAppleSiliconHasStats() throws {
    #if arch(arm64)
    #expect(try #require(Stats.readGPU()).stats != nil)
    #endif
}
```

`URLResourceValues` properties are get-only for volume keys: the builder introduces `public struct VolumeValues: Sendable { name: String?; total: Int?; availableImportant: Int64?; available: Int?; isInternal: Bool?; isRemovable: Bool?; isRoot: Bool? }` with `init(_ values: URLResourceValues)` and makes the signature `Stats.volume(path: String, values: VolumeValues) -> Volume?`; tests construct `VolumeValues` directly.

- [ ] **Step 2:** `swift test` → FAIL (compile).
- [ ] **Step 3:** Implement.
- [ ] **Step 4:** `swift test` → PASS; lint clean.
- [ ] **Step 5:** Commit `feat(core): memory breakdown, swap, pressure, GPU, disk, volumes, network details`.

---

### Task 4: Metric and Settings (core)

**Files:**
- Create: `Sources/MenuStatsCore/Metric.swift`, `Settings.swift`
- Test: `Tests/MenuStatsTests/SettingsTests.swift`

**Interfaces:**
- Produces:
  - `public enum Metric: String, CaseIterable, Sendable, Identifiable { case cpu, gpu, memory, disk, network, battery }` — `allCases` order is the menu bar order left→right; `title` ("CPU", "GPU", "Memory", "Disk", "Network", "Battery"); `symbol` (SF Symbol name; battery's dynamic symbol comes from `Battery.symbol`); `defaultEnabled` (all except `.battery`).
  - `@MainActor @Observable public final class Settings`:
    - `init(defaults: UserDefaults = .standard, available: Set<Metric> = Set(Metric.allCases))`
    - `public var available: Set<Metric>` (app sets it: `.battery` only when a battery is present)
    - `public private(set) var enabled: Set<Metric>` (persisted as `[String]` under key `"enabledMetrics"`)
    - `public var visible: [Metric]` — `Metric.allCases` filtered by `enabled ∩ available`
    - `public func canDisable(_ metric: Metric) -> Bool` — false if disabling would leave `visible` empty
    - `public func setEnabled(_ on: Bool, for metric: Metric)` — ignores a disable that `canDisable` refuses
    - `public var interval: Double` (key `"updateInterval"`, default `2`, `static let allowedIntervals: [Double] = [1, 2, 5]`; values not in the list fall back to 2)
    - If the stored set yields an empty `visible` (e.g. only battery on a desktop), `visible` falls back to the defaults.

- [ ] **Step 1: Failing tests** (each test uses `UserDefaults(suiteName: UUID().uuidString)!`)

```swift
@MainActor @Test func defaultsEnableAllButBattery() {
    #expect(makeSettings().visible == [.cpu, .gpu, .memory, .disk, .network])
    #expect(makeSettings().interval == 2)
}
@MainActor @Test func settingsPersistAcrossInstances() {
    let d = freshDefaults(); let s = Settings(defaults: d)
    s.setEnabled(false, for: .gpu); s.interval = 5
    let t = Settings(defaults: d)
    #expect(!t.enabled.contains(.gpu)); #expect(t.interval == 5)
}
@MainActor @Test func lastVisibleItemCannotBeDisabled() {
    let s = makeSettings()
    for m in [Metric.cpu, .gpu, .memory, .disk] { s.setEnabled(false, for: m) }
    #expect(!s.canDisable(.network)); s.setEnabled(false, for: .network)
    #expect(s.visible == [.network])
}
@MainActor @Test func batteryDoesNotCountWhenUnavailable() {          // Review Focus 1
    let s = Settings(defaults: freshDefaults(), available: Set(Metric.allCases).subtracting([.battery]))
    s.setEnabled(true, for: .battery)
    for m in [Metric.cpu, .gpu, .memory, .disk] { s.setEnabled(false, for: m) }
    #expect(!s.canDisable(.network))
    #expect(s.visible == [.network])
}
@MainActor @Test func storedOnlyBatteryOnDesktopFallsBackToDefaults() { /* write ["battery"] to defaults, available without battery → visible == defaults */ }
@MainActor @Test func invalidIntervalFallsBackToTwo() { /* defaults "updateInterval" = 3 → interval == 2 */ }
```

- [ ] **Step 2:** `swift test` → FAIL.
- [ ] **Step 3:** Implement.
- [ ] **Step 4:** `swift test` → PASS; lint clean.
- [ ] **Step 5:** Commit `feat(core): Metric and persisted Settings`.

---

### Task 5: SystemReading and Monitor (core)

**Files:**
- Create: `Sources/MenuStatsCore/SystemReading.swift`, `Sources/MenuStatsCore/Monitor.swift`
- Test: `Tests/MenuStatsTests/MonitorTests.swift` (with a `FakeReader`)

**Interfaces:**
- Consumes: all readers from Tasks 1–3; `Settings`, `Metric` from Task 4.
- Produces:
  - `@MainActor public protocol SystemReading { func cpuTicks() -> CPUTicks?; func coreTicks() -> [CPUTicks]; func coreLayout() -> CoreLayout?; func processTimes() -> [Int32: ProcessTimes]; func memoryPages() -> MemoryPages?; func swap() -> Swap?; func memoryPressure() -> MemoryPressure; func gpu() -> GPUReading?; func diskBytes() -> DiskBytes; func volumes() -> [Volume]; func netBytes() -> NetBytes; func networkDetails() -> NetworkDetails?; func battery() -> Battery? }`
  - `public struct LiveSystemReader: SystemReading` (forwards to `Stats.read*`).
  - `@MainActor @Observable public final class Monitor`:
    - `public static let historyLength = 120`
    - `public init(settings: Settings, reader: any SystemReading = LiveSystemReader(), pageSize: UInt64 = UInt64(getpagesize()), memoryTotal: UInt64 = ProcessInfo.processInfo.physicalMemory)`
    - `public func start()` — Task loop: `sample(elapsed:)` with measured `ContinuousClock` elapsed, then sleep `settings.interval` (re-read every iteration).
    - `func sample(elapsed seconds: Double)` (internal; tests call it directly)
    - `public var detailMetrics: Set<Metric>` — popups currently open; per-core loads, top processes, swap/pressure, volumes and network details are read only for metrics in this set (volumes also on mount/unmount via `refreshVolumes()`).
    - `public func refreshVolumes()`
    - Published state (all `public private(set)`): `cpu: CPULoad`, `cpuHistory: History`, `coreLoads: [Double]`, `coreLayout: CoreLayout?`, `topProcesses: [ProcessCPU]`; `gpu: GPUReading?`, `gpuHistory: History`; `memory: MemoryBreakdown`, `memoryTotal: UInt64`, `memoryHistory: History` (fraction used), `swap: Swap?`, `pressure: MemoryPressure`; `diskRead: Double`, `diskWrite: Double`, `diskReadHistory`, `diskWriteHistory: History`, `volumes: [Volume]`; `download`, `upload: Double`, `downloadHistory`, `uploadHistory: History`, `networkDetails: NetworkDetails?`, `totalReceived`, `totalSent: UInt64` (sum of non-negative deltas since start); `battery: Battery?`, `batteryHistory: History`.
    - `public var startupVolume: Volume?` (volumes are always read for the menu bar disk %, at most every 30 s or on mount events — builder's call how; the startup one drives the label).
  - Only metrics in `settings.visible` (plus `detailMetrics`) are sampled; histories of disabled metrics are kept, not cleared.

- [ ] **Step 1: Failing tests**

```swift
@MainActor @Test func ratesUseMeasuredElapsedTime() {             // Review Focus 3
    let reader = FakeReader(); let m = Monitor(settings: makeSettings(), reader: reader)
    reader.net = NetBytes(received: 0, sent: 0); m.sample(elapsed: 5)
    reader.net = NetBytes(received: 1_000, sent: 500); m.sample(elapsed: 1)
    #expect(m.download == 1_000); #expect(m.upload == 500); #expect(m.totalReceived == 1_000)
}
@MainActor @Test func diskRateIsZeroWhenTotalsDropAfterEject() {    // Review Focus 2
    let reader = FakeReader(); let m = Monitor(settings: makeSettings(), reader: reader)
    reader.disk = DiskBytes(read: 10_000, written: 10_000); m.sample(elapsed: 2)
    reader.disk = DiskBytes(read: 4_000, written: 4_000); m.sample(elapsed: 2)
    #expect(m.diskRead == 0); #expect(m.diskWrite == 0)
}
@MainActor @Test func disabledMetricIsNotSampledButKeepsHistory() {
    let reader = FakeReader(); let s = makeSettings(); let m = Monitor(settings: s, reader: reader)
    reader.ticks = [.init(user: 0, system: 0, idle: 0, nice: 0), .init(user: 10, system: 0, idle: 10, nice: 0)]
    m.sample(elapsed: 1); m.sample(elapsed: 1)
    #expect(m.cpuHistory.values.count == 1)
    s.setEnabled(false, for: .cpu); let calls = reader.cpuTickCalls
    m.sample(elapsed: 1)
    #expect(reader.cpuTickCalls == calls); #expect(m.cpuHistory.values.count == 1)
}
@MainActor @Test func gpuWithoutStatsRecordsNoHistory() {           // Review Focus 5
    let reader = FakeReader(); reader.gpuReading = GPUReading(name: "Intel", stats: nil)
    let m = Monitor(settings: makeSettings(), reader: reader); m.sample(elapsed: 1)
    #expect(m.gpu?.stats == nil); #expect(m.gpuHistory.values.isEmpty)
}
@MainActor @Test func detailsOnlyReadWhileOpen() {
    let reader = FakeReader(); let m = Monitor(settings: makeSettings(), reader: reader)
    m.sample(elapsed: 1); #expect(reader.processCalls == 0)
    m.detailMetrics = [.cpu]; m.sample(elapsed: 1); #expect(reader.processCalls == 1)
}
@MainActor @Test func historiesAreCappedAtHistoryLength() { /* 130 samples → cpuHistory.values.count == 120 */ }
```

- [ ] **Step 2:** `swift test` → FAIL.
- [ ] **Step 3:** Implement.
- [ ] **Step 4:** `swift test` → PASS; lint clean.
- [ ] **Step 5:** Commit `feat(core): Monitor sampler with injectable system reader`.

---

### Task 6: Status items, menu bar labels and popover plumbing (app)

**Files:**
- Create: `Sources/MenuStats/StatusBarController.swift`, `MenuBarLabel.swift`, `Popups/PopupScaffold.swift`, `Popups/HistoryChart.swift`
- Modify: `Sources/MenuStats/App.swift` (replace the ported v0.1.0 panel with `NSApplicationDelegateAdaptor`/`AppDelegate`; delete the temporary panel code)
- Add to `Format.swift` (core) with tests in `FormatTests.swift`: `Format.ago(seconds: Double) -> String` (`0 → "now"`, `12 → "12s ago"`, `125 → "2m 5s ago"`), `Format.labelPercent(_ fraction: Double?) -> String` (`nil → "—"`, `0.234 → "23%"`).

**Interfaces:**
- Consumes: `Monitor`, `Settings`, `Metric`, `History`, `Format`.
- Produces:
  - `@MainActor final class StatusBarController { init(monitor: Monitor, settings: Settings, openSettings: @escaping () -> Void) }` — one `NSStatusItem` per `settings.visible` metric, created/removed when `visible` changes (observe with `withObservationTracking`, re-arming); keeps `Metric.allCases` order (insert by recreating items right-to-left is acceptable).
  - Label: `MenuBarLabel(metric:monitor:)` SwiftUI view hosted in the status button via `NSHostingView`; icon + value (`Format.labelPercent`; network: two stacked 9-pt lines `↑ <rate>` / `↓ <rate>`). Width must not jitter: reserve width using the widest expected string (`"100%"`, `"↑ 999.9 MB/s"`) with hidden placeholder text.
  - Click toggles a transient `NSPopover` with `NSHostingController(rootView: popup(for: metric))`; opening one closes any other; `monitor.detailMetrics` = metrics whose popover is shown (update on show/close via `NSPopoverDelegate`).
  - `struct PopupScaffold<Detail: View>: View { init(metric: Metric, value: String, openSettings: @escaping () -> Void, @ViewBuilder chart: () -> some View, @ViewBuilder detail: () -> Detail) }` — header (symbol + title, big monospaced value), chart, detail, divider, footer (`Settings…` with gear, `Quit` ⌘Q). Width 320, glass styling as v0.1.0.
  - `struct HistoryChart: View { struct Series { name: String; values: [Double]; color: Color }; init(series: [Series], maxValue: Double?, format: (Double) -> String, interval: Double) }` — Catmull-Rom area+line with gradient, y-axis gridlines labelled with `format`, x hidden, legend when >1 series, hover (`chartOverlay` + `onContinuousHover`) shows a rule mark and `"<value> · <Format.ago(...)>"`. Height 120.
  - Temporary `popup(for:)` returns `PopupScaffold` with only the chart for every metric; Tasks 7–8 fill the details.

- [ ] **Step 1:** Write failing `Format.ago`/`labelPercent` tests; `swift test` → FAIL; implement; PASS.
- [ ] **Step 2:** Implement controller, label, scaffold, chart; AppDelegate creates `Settings(available:)` (battery available iff `Stats.readBatteryProperties()` parses), `Monitor`, `monitor.start()`, controller; observes `NSWorkspace.didMountNotification`/`didUnmountNotification` → `monitor.refreshVolumes()`.
- [ ] **Step 3:** `swift build && swift test && swiftlint lint --strict` → pass.
- [ ] **Step 4:** Manual check: `swift build && .build/debug/MenuStats &` → five items appear in order with live values; clicking each opens a popover with a moving graph; clicking another closes the first; `pkill MenuStats`. Report what you saw.
- [ ] **Step 5:** Commit `feat(app): per-metric status items with popovers and history charts`.

---

### Task 7: CPU, GPU and Memory popups (app)

**Files:**
- Create: `Sources/MenuStats/Popups/CPUPopup.swift`, `GPUPopup.swift`, `MemoryPopup.swift`
- Modify: `StatusBarController.swift` (`popup(for:)`)

**Interfaces:**
- Consumes: `PopupScaffold`, `HistoryChart`, `Monitor` state from Task 5.
- Produces: `CPUPopup(monitor:openSettings:)`, `GPUPopup(...)`, `MemoryPopup(...)`.

Content (from spec):
- CPU: chart of `cpuHistory` (0…1, `%`); rows User / System / Idle; per-core bars (small vertical capsules, labelled "Efficiency" / "Performance" groups when `coreLayout` is present); "Top processes" — up to 5 rows name + `%` of one core.
- GPU: title row shows `gpu.name`; chart of `gpuHistory`; rows Renderer / Tiler when present; if `gpu?.stats == nil` show "GPU statistics are not available on this Mac." instead of the chart.
- Memory: chart of `memoryHistory` (0…1); value `"<used> / <total>"` with `Format.memory`; rows App, Wired, Compressed, Cached files, Swap used (`"<used> of <total>"`), Pressure (coloured: green/yellow/red label "Normal"/"Warning"/"Critical").

- [ ] **Step 1:** Implement the three views and wire them.
- [ ] **Step 2:** `swift build && swift test && swiftlint lint --strict` → pass.
- [ ] **Step 3:** Manual check: run, open each popup, run `yes > /dev/null & sleep 5; kill %1` and see CPU and the top-process list react. Report.
- [ ] **Step 4:** Commit `feat(app): CPU, GPU and memory popups`.

---

### Task 8: Disk, Network and Battery popups (app)

**Files:**
- Create: `Sources/MenuStats/Popups/DiskPopup.swift`, `NetworkPopup.swift`, `BatteryPopup.swift`
- Modify: `StatusBarController.swift`

**Interfaces:**
- Produces: `DiskPopup`, `NetworkPopup`, `BatteryPopup` (same init shape as Task 7).

Content:
- Disk: header value = startup volume `%` full; two-series chart Read (blue) / Write (orange) with `Format.rate`; current read/write rates; one row per `monitor.volumes`: icon (`internaldrive` for internal, `externaldrive` for external, `externaldrive.badge.usb`-style or plain for removable — builder picks existing SF Symbols), name, `"<used> of <total>"` (`Format.bytes`, decimal like Finder), capacity `ProgressView`. List animates rows in/out.
- Network: two-series chart Download (green) / Upload (orange); current rates; Interface (`displayName (bsdName)`), Local IP (`ipv4` or "—"), Received / Sent since launch.
- Battery: v0.1.0 content (charge, state, health, cycles, temperature) + `batteryHistory` chart (0…1); menu bar label uses `Battery.symbol`.

- [ ] **Step 1:** Implement and wire.
- [ ] **Step 2:** `swift build && swift test && swiftlint lint --strict` → pass.
- [ ] **Step 3:** Manual check: open Disk popup; mount a disk image (`hdiutil create -size 50m -fs APFS -volname MSTest $TMPDIR/ms.dmg && hdiutil attach $TMPDIR/ms.dmg`) → "MSTest" row appears; `hdiutil detach /Volumes/MSTest` → row disappears, no crash. Report.
- [ ] **Step 4:** Commit `feat(app): disk, network and battery popups`.

---

### Task 9: Settings window (app)

**Files:**
- Create: `Sources/MenuStats/SettingsView.swift`
- Modify: `App.swift` (AppDelegate owns a single `NSWindow` with `NSHostingController(rootView: SettingsView(...))`, `openSettings()` creates it once, `NSApp.activate()`, `makeKeyAndOrderFront`)

**Interfaces:**
- Consumes: `Settings` (`available`, `enabled`, `canDisable`, `setEnabled`, `interval`, `allowedIntervals`).
- Produces: `SettingsView(settings: Settings)`.

Content: "Menu bar items" section — a `Toggle` per `Metric.allCases` with symbol + title, hidden for unavailable metrics; a toggle is disabled when it is on and `!canDisable`. "Update interval" — segmented picker 1 s / 2 s / 5 s. Footer: `"MenuStats <version>"` and a `Link("Documentation", destination: URL(string: "https://volaka.github.io/macos-stats-utility/")!)`. Window title "MenuStats Settings", not resizable.

- [ ] **Step 1:** Implement.
- [ ] **Step 2:** `swift build && swift test && swiftlint lint --strict` → pass.
- [ ] **Step 3:** Manual check: open Settings from a popup; turn GPU off → its item disappears immediately; turn it on → reappears in its slot; turn all but one off → last toggle disabled; set 1 s → values update every second; relaunch → choices kept. Report.
- [ ] **Step 4:** Commit `feat(app): settings window`.

---

### Task 10: Icon, app bundle, just recipes, license, CI

**Files:**
- Create: `scripts/make-icon.swift` (own artwork: e.g. a rounded-square background with three rising bars/graph line in the docs accent colour — builder's call), `packaging/AppIcon.icns`, `scripts/build-app.sh`, `LICENSE`, `mise.toml`, `.github/workflows/ci.yml`
- Modify: `justfile`, `.gitignore`
- Delete: `scripts/bundle.sh`

**Interfaces:**
- Produces: `scripts/build-app.sh <path/to/MenuStats.app>` — `swift build -c release --arch arm64 --arch x86_64 --disable-sandbox` (honours `SKIP_BUILD=1`), binary from `swift build ... --show-bin-path`, copies `Sources/MenuStats/Info.plist` and `packaging/AppIcon.icns`, `codesign --force --deep --sign -`.
- `justfile` recipes: `default` (list), `dev` (debug build, kill, run `.build/debug/MenuStats`), `build`, `test`, `lint`, `check` (build lint test), `bundle` (`scripts/build-app.sh "$PWD/build/MenuStats.app"`), `run` (bundle, kill, `open build/MenuStats.app`), `kill`, `clean` (`.build build *.zip *.sha256`), `icon`. (Release recipes come in Task 11.)
- `LICENSE`: standard MIT text, `Copyright (c) 2026 Hasan Can Volaka`.
- `mise.toml`: `[tools] just = "latest"`.
- `.gitignore`: `.build/ build/ *.zip *.sha256 MenuStats.app site/ .cache/ .venv/ .DS_Store .claude/ .idea/ .vscode/`.
- `ci.yml`: as BrewNotifier's but `runs-on: macos-26`, steps build, test, `brew install swiftlint && swiftlint lint --strict`.

- [ ] **Step 1:** Implement all files; `just icon` produces `packaging/AppIcon.icns`.
- [ ] **Step 2:** `just check` → pass. `just bundle` → `build/MenuStats.app`; `lipo -archs build/MenuStats.app/Contents/MacOS/MenuStats` → `x86_64 arm64`; `build/MenuStats.app/Contents/MacOS/MenuStats --version` → `MenuStats 0.1.0`; `codesign -v build/MenuStats.app` → no output, exit 0.
- [ ] **Step 3:** Commit `build: app icon, universal bundle script, just recipes, MIT license, CI`.

---

### Task 11: Release tooling and Homebrew formula

**Files:**
- Create: `scripts/update-tap.sh`, `packaging/menustats.rb`
- Modify: `justfile` (add `bump`, `package`, `release`)

**Interfaces:**
- `just bump X.Y.Z`: validate semver; `plutil -replace CFBundleShortVersionString` in `Sources/MenuStats/Info.plist`; sed `AppVersion.current` in `Sources/MenuStatsCore/Version.swift`.
- `just package X.Y.Z`: `scripts/build-app.sh "$PWD/build/MenuStats.app"`; `ditto -c -k --sequesterRsrc --keepParent build/MenuStats.app MenuStats-X.Y.Z-macos-universal.zip`; `shasum -a 256 <zip> > <zip>.sha256`.
- `scripts/update-tap.sh <version> [tap dir]` modelled on `../notekeeper/scripts/update-tap.sh`: reads `<zip>.sha256` from `BASE_URL` (default `https://github.com/volaka/macos-stats-utility/releases/download/v<version>`; `BASE_URL` may be a `file://` directory), validates hex, writes `<tap>/Formula/menustats.rb` from the same text as `packaging/menustats.rb` with url/sha filled.
- `packaging/menustats.rb` (template; `__URL__`/`__SHA256__` placeholders, script substitutes):

```ruby
class Menustats < Formula
  desc "Menu bar app with live CPU, GPU, memory, disk and network graphs"
  homepage "https://volaka.github.io/macos-stats-utility/"
  url "__URL__"
  sha256 "__SHA256__"
  license "MIT"

  depends_on macos: :tahoe

  def install
    prefix.install "MenuStats.app"
    (bin/"menustats").write <<~SH
      #!/bin/sh
      exec open "#{opt_prefix}/MenuStats.app"
    SH
  end

  service do
    run opt_prefix/"MenuStats.app/Contents/MacOS/MenuStats"
    run_type :immediate
    log_path var/"log/menustats.log"
    error_log_path var/"log/menustats.log"
  end

  def caveats
    <<~EOS
      Start MenuStats now and at every login:
        brew services start volaka/tap/menustats

      Or start it once with:
        menustats

      To also have it in Applications (remove any copy you put there by hand first):
        ln -s #{opt_prefix}/MenuStats.app /Applications/MenuStats.app
    EOS
  end

  test do
    assert_match "MenuStats #{version}", shell_output("#{prefix}/MenuStats.app/Contents/MacOS/MenuStats --version")
  end
end
```

- `just release X.Y.Z`: BrewNotifier's guards (semver, on main, clean, equals origin/main, Info.plist + `AppVersion.current` match, CHANGELOG `## [X.Y.Z]` non-empty, tag free, `gh` present) → `just check` → `just package X.Y.Z` → tag + push → `gh release create vX.Y.Z --repo volaka/macos-stats-utility --title vX.Y.Z --notes-file <notes> <zip> <zip>.sha256` → clone `git@github.com:volaka/homebrew-tap.git` to a temp dir, `scripts/update-tap.sh X.Y.Z <tmp>`, commit `menustats X.Y.Z`, push → `gh workflow run docs.yml --repo volaka/macos-stats-utility --ref main` (warn only on failure).

- [ ] **Step 1:** Implement. `bash -n` / `sh -n` on scripts; `just --summary` lists the recipes. **Do not run `just release`.**
- [ ] **Step 2:** `just package 0.1.0` → zip and `.sha256` exist; `unzip -l` shows `MenuStats.app/` at top level.
- [ ] **Step 3: Throwaway-tap verification (owner approved).**

```bash
brew tap-new --no-git menustats-local/test
TAP="$(brew --repository)/Library/Taps/menustats-local/homebrew-test"
BASE_URL="file://$PWD" scripts/update-tap.sh 0.1.0 "$TAP"
brew install --formula menustats-local/test/menustats
brew test menustats-local/test/menustats
brew audit --strict --formula menustats-local/test/menustats || true   # report findings; local tap/url warnings are expected
brew uninstall --formula menustats-local/test/menustats
brew untap menustats-local/test
```

Expected: install succeeds, `brew test` passes, after cleanup `brew tap` no longer lists `menustats-local/test` and `brew list menustats` errors. Report audit output. If `brew tap-new` requires git, drop `--no-git`.
- [ ] **Step 4:** `just clean`. Commit `build: release recipes, tap updater and Homebrew formula template`.

---

### Task 12: Documentation site, README, CHANGELOG, version 1.0.0

**Files:**
- Create: `mkdocs.yml`, `requirements-docs.txt`, `scripts/docs-release-note.sh` (copy), `docs/stylesheets/family.css` (byte-identical copy of `../macos-homebrew-plugin/docs/stylesheets/family.css`), `docs/stylesheets/accent.css`, `docs/images/logo.png` (from the icon, 256 px via `sips`), `docs/index.md`, `docs/tutorials/first-stats.md`, `docs/how-to/{choose-items,change-interval,run-at-login,external-drives,update-or-uninstall,troubleshoot}.md`, `docs/reference/{menu-bar,popups,settings,files}.md`, `docs/explanation/{how-numbers-are-measured,privacy-and-performance}.md`, `.github/workflows/docs.yml`, `CHANGELOG.md`
- Modify: `README.md`, version via `just bump 1.0.0`

**Interfaces:**
- `mkdocs.yml`: copy BrewNotifier's structure (theme material/modern, features, palette toggles, `extra_css`, markdown extensions, `exclude_docs: superpowers/`, `copyright: !ENV [DOCS_RELEASE_NOTE, ""]`, `validation: anchors: warn`) with `site_name: MenuStats`, MenuStats description, `site_url`/`repo_url`/`repo_name` for `volaka/macos-stats-utility`, logo `images/logo.png`, nav matching the files above.
- `accent.css`: MenuStats accent (suggested teal: light `#0f6e6e`, dark `#5cc8c8`; builder may adjust for contrast ≥ 4.5:1 on the family backgrounds).
- `docs.yml`: BrewNotifier's, with version read from `Sources/MenuStatsCore/Version.swift` and app name `MenuStats`.
- Screenshots referenced as `docs/images/menubar.png`, `cpu-popup.png`, `gpu-popup.png`, `memory-popup.png`, `disk-popup.png`, `network-popup.png`, `settings.png`. Until Task 13 provides them, the build is checked with those image references temporarily commented as `<!-- screenshot: … -->`; Task 13 restores them.
- Content: everything in the spec's "Docs and repo files" section; reference pages list every popup row with its meaning and source; explanation covers memory-used definition, physical interfaces only (no VPN double count), GPU source and Intel `—`, disk space vs activity, offline/no permissions, sampling cost. Troubleshoot covers items hidden behind the notch (turn some off), GPU `—`, app not starting (`brew services info menustats`, log at `$(brew --prefix)/var/log/menustats.log`), ad-hoc signing note.
- `CHANGELOG.md`: Keep a Changelog header like BrewNotifier's; `## [Unreleased]`, `## [1.0.0] - 2026-12-07` (Added/Changed sections covering all of this plan), `## [0.1.0] - 2026-11-02` (initial single-panel menu bar app: CPU, memory, network, battery).
- `README.md`: like BrewNotifier's README shape: description, screenshot (`docs/images/menubar.png`), features, requirements (macOS 26), install (`brew install volaka/tap/menustats`, `brew services start volaka/tap/menustats`), build from source (`just check`, `just run`), docs link, license MIT.

- [ ] **Step 1:** `just bump 1.0.0`; `swift test` → pass.
- [ ] **Step 2:** Write docs, README, CHANGELOG, workflow.
- [ ] **Step 3:** `python3 -m venv .venv && .venv/bin/pip install -r requirements-docs.txt && .venv/bin/zensical build --clean --strict` → succeeds with no warnings. `cmp docs/stylesheets/family.css ../macos-homebrew-plugin/docs/stylesheets/family.css` → identical.
- [ ] **Step 4:** Commit `docs: user documentation, README, CHANGELOG; bump to 1.0.0`.

---

### Task 13: Screenshots and final verification (controller, with screen control)

Done by the controlling session using computer use (owner approved), not a subagent.

- [ ] **Step 1:** `just run`; capture the menu bar region and each popup (CPU, GPU, Memory, Disk with an attached test disk image, Network) and the Settings window into `docs/images/*.png` (names from Task 12); detach the test image afterwards.
- [ ] **Step 2:** Restore the image references in docs and README; `zensical build --clean --strict` → succeeds.
- [ ] **Step 3:** `just check` → pass; `just package 1.0.0` → zip + sha; `just clean`.
- [ ] **Step 4:** Commit `docs: screenshots`.
- [ ] **Step 5:** Whole-branch review, then hand off to the owner: merge `feat/v1.0.0` to main, push, make repo public + enable Pages (Actions), then `just release 1.0.0` — only on the owner's go.
