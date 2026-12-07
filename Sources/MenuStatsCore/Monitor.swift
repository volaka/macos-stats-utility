import Foundation
import Observation

/// Samples the system at `Settings.interval`; only visible metrics and open detail popups are read.
@MainActor @Observable
public final class Monitor {
    public static let historyLength = 120
    private static let volumeRefreshSeconds = 30.0
    static let flushSeconds = 30.0
    static let pruneSeconds = 3600.0

    public var detailMetrics: Set<Metric> = []

    public private(set) var cpu = CPULoad.zero
    public private(set) var cpuHistory = History(limit: historyLength)
    public private(set) var coreLoads: [Double] = []
    public private(set) var coreLayout: CoreLayout?
    public private(set) var topProcesses: [ProcessCPU] = []

    public private(set) var gpu: GPUReading?
    public private(set) var gpuHistory = History(limit: historyLength)

    public private(set) var memory = MemoryBreakdown(app: 0, wired: 0, compressed: 0, cached: 0, used: 0)
    public let memoryTotal: UInt64
    public private(set) var memoryHistory = History(limit: historyLength)
    public private(set) var swap: Swap?
    public private(set) var pressure = MemoryPressure.normal

    public private(set) var diskRead = 0.0
    public private(set) var diskWrite = 0.0
    public private(set) var diskReadHistory = History(limit: historyLength)
    public private(set) var diskWriteHistory = History(limit: historyLength)
    public private(set) var volumes: [Volume] = []

    public private(set) var download = 0.0
    public private(set) var upload = 0.0
    public private(set) var downloadHistory = History(limit: historyLength)
    public private(set) var uploadHistory = History(limit: historyLength)
    public private(set) var networkDetails: NetworkDetails?
    public private(set) var totalReceived: UInt64 = 0
    public private(set) var totalSent: UInt64 = 0

    public private(set) var battery: Battery?
    public private(set) var batteryHistory = History(limit: historyLength)

    /// The startup volume drives the menu bar disk label.
    public var startupVolume: Volume? { volumes.first { $0.isStartup } }

    @ObservationIgnored private let settings: Settings
    @ObservationIgnored private let reader: any SystemReading
    @ObservationIgnored private let pageSize: UInt64
    @ObservationIgnored private var task: Task<Void, Never>?

    @ObservationIgnored private var lastTicks: CPUTicks?
    @ObservationIgnored private var lastCoreTicks: [CPUTicks]?
    @ObservationIgnored private var lastProcesses: [Int32: ProcessTimes]?
    @ObservationIgnored private var processSeconds = 0.0
    @ObservationIgnored private var lastDisk: DiskBytes?
    @ObservationIgnored private var lastNet: [String: NetBytes]?
    @ObservationIgnored private var volumesRead = false
    @ObservationIgnored private var volumeSeconds = 0.0
    /// The volume read in progress; at most one runs.
    @ObservationIgnored private(set) var volumeTask: Task<Void, Never>?
    @ObservationIgnored private var volumesRequested = false
    @ObservationIgnored private(set) var pruneTask: Task<Void, Never>?

    @ObservationIgnored private let store: HistoryStore?
    @ObservationIgnored private let now: @Sendable () -> Double
    @ObservationIgnored private var pending: [StoredSample] = []
    @ObservationIgnored private var appendTask: Task<Void, Never>?
    /// Seconds accumulated since the last flush; `historyMaintenance()` flushes at 30.
    @ObservationIgnored var secondsSinceFlush = 0.0
    /// Starts due so the first maintenance pass prunes; then hourly.
    @ObservationIgnored var secondsSincePrune = Monitor.pruneSeconds

    public init(
        settings: Settings,
        reader: any SystemReading = LiveSystemReader(),
        pageSize: UInt64 = UInt64(getpagesize()),
        memoryTotal: UInt64 = ProcessInfo.processInfo.physicalMemory,
        store: HistoryStore? = nil,
        now: @escaping @Sendable () -> Double = { Date().timeIntervalSince1970 }
    ) {
        self.store = store
        self.now = now
        self.settings = settings
        self.reader = reader
        self.pageSize = pageSize
        self.memoryTotal = memoryTotal
    }

    public func start() {
        guard task == nil else { return }
        task = Task { [weak self] in
            await self?.restore()
            let clock = ContinuousClock()
            var last = clock.now
            while !Task.isCancelled {
                guard let self else { return }
                let tick = clock.now
                self.sample(elapsed: (tick - last) / .seconds(1))
                await self.historyMaintenance()
                last = tick
                let interval = self.settings.interval
                try? await clock.sleep(for: .seconds(interval))
            }
        }
    }

    /// Refills the in-memory histories from disk with samples inside the graph window.
    public func restore() async {
        guard let store else { return }
        let end = now()
        let cutoff = end - Double(Self.historyLength) * settings.interval
        for series in Series.allCases {
            let rows = await store.recent(series, since: cutoff, until: end, limit: Self.historyLength)
            for row in rows { record(row.value, for: series) }
        }
    }

    /// Writes buffered samples to disk now (also used on quit).
    public func flushHistory() async {
        guard let store else { return }
        await appendTask?.value
        await store.flush()
        secondsSinceFlush = 0
    }

    /// Flushes every 30 s and prunes at launch and then hourly, counted in sampled seconds.
    func historyMaintenance() async {
        guard let store else { return }
        if secondsSinceFlush >= Self.flushSeconds { await flushHistory() }
        if secondsSincePrune >= Self.pruneSeconds {
            secondsSincePrune = 0
            let cutoff = now() - settings.retention
            // Not awaited: sampling must not wait for the delete.
            pruneTask = Task { await store.prune(olderThan: cutoff) }
        }
    }

    private func record(_ value: Double, for series: Series) {
        switch series {
        case .cpu: cpuHistory.append(value)
        case .gpu: gpuHistory.append(value)
        case .memory: memoryHistory.append(value)
        case .diskRead: diskReadHistory.append(value)
        case .diskWrite: diskWriteHistory.append(value)
        case .netDown: downloadHistory.append(value)
        case .netUp: uploadHistory.append(value)
        case .battery: batteryHistory.append(value)
        }
    }

    private func persist(_ value: Double, _ series: Series) {
        guard store != nil else { return }
        pending.append(StoredSample(series: series, ts: now(), value: value))
    }

    /// Reads the volume list without blocking and publishes it when it arrives. While a read is
    /// running, further calls only make it read once more, so a stuck disk cannot pile up reads.
    public func refreshVolumes() {
        volumesRead = true
        volumeSeconds = 0
        volumesRequested = true
        guard volumeTask == nil else { return }
        volumeTask = Task { [weak self, reader] in
            while self?.volumesRequested == true {
                self?.volumesRequested = false
                let list = await reader.volumes()
                if self?.volumes != list { self?.volumes = list }
            }
            self?.volumeTask = nil
        }
    }

    func sample(elapsed seconds: Double) {
        let active = Set(settings.visible).union(detailMetrics)
        sampleCPU(active.contains(.cpu), seconds: seconds)
        sampleGPU(active.contains(.gpu))
        sampleMemory(active.contains(.memory))
        sampleDisk(active.contains(.disk), seconds: seconds)
        sampleNetwork(active.contains(.network), seconds: seconds)
        sampleBattery(active.contains(.battery))
        secondsSinceFlush += seconds
        secondsSincePrune += seconds
        submitPending()
    }

    /// Hands the tick's samples to the store in order (each task waits for the previous one).
    private func submitPending() {
        guard let store, !pending.isEmpty else { return }
        let batch = pending
        pending = []
        let previous = appendTask
        appendTask = Task {
            await previous?.value
            await store.append(batch)
        }
    }

    private func sampleCPU(_ isActive: Bool, seconds: Double) {
        guard isActive else {
            lastTicks = nil
            lastCoreTicks = nil
            lastProcesses = nil
            return
        }
        if let ticks = reader.cpuTicks() {
            if let lastTicks {
                cpu = Stats.cpuLoad(from: lastTicks, to: ticks)
                cpuHistory.append(cpu.total)
                persist(cpu.total, .cpu)
            }
            lastTicks = ticks
        }
        guard detailMetrics.contains(.cpu) else {
            lastCoreTicks = nil
            lastProcesses = nil
            return
        }
        if coreLayout == nil { coreLayout = reader.coreLayout() }
        let cores = reader.coreTicks()
        if let lastCoreTicks { coreLoads = Stats.coreLoads(from: lastCoreTicks, to: cores) }
        lastCoreTicks = cores

        processSeconds += seconds
        let processes = reader.processTimes()
        if let lastProcesses {
            topProcesses = Stats.topProcesses(
                previous: lastProcesses, current: processes, elapsedNanos: UInt64(max(processSeconds, 0) * 1e9))
        }
        lastProcesses = processes
        processSeconds = 0
    }

    private func sampleGPU(_ isActive: Bool) {
        guard isActive else { return }
        let reading = reader.gpu()
        // A failed read keeps the last value; only a Mac that never reported one shows none.
        if reading?.stats != nil || gpu?.stats == nil { gpu = reading }
        if let stats = reading?.stats {
            gpuHistory.append(stats.utilization)
            persist(stats.utilization, .gpu)
        }
    }

    private func sampleMemory(_ isActive: Bool) {
        guard isActive else { return }
        if let pages = reader.memoryPages() {
            memory = Stats.memoryBreakdown(pages, pageSize: pageSize)
            if memoryTotal > 0 {
                let fraction = Double(memory.used) / Double(memoryTotal)
                memoryHistory.append(fraction)
                persist(fraction, .memory)
            }
        }
        if detailMetrics.contains(.memory) {
            swap = reader.swap()
            pressure = reader.memoryPressure()
        }
    }

    private func sampleDisk(_ isActive: Bool, seconds: Double) {
        guard isActive else {
            lastDisk = nil
            return
        }
        let bytes = reader.diskBytes()
        if let lastDisk {
            diskRead = Stats.rate(from: lastDisk.read, to: bytes.read, seconds: seconds)
            diskWrite = Stats.rate(from: lastDisk.written, to: bytes.written, seconds: seconds)
            diskReadHistory.append(diskRead)
            persist(diskRead, .diskRead)
            diskWriteHistory.append(diskWrite)
            persist(diskWrite, .diskWrite)
        }
        lastDisk = bytes

        volumeSeconds += seconds
        let isDue = !volumesRead || detailMetrics.contains(.disk) || volumeSeconds >= Self.volumeRefreshSeconds
        // Skipped while a read is running: it will deliver what this one would.
        if isDue, volumeTask == nil { refreshVolumes() }
    }

    private func sampleNetwork(_ isActive: Bool, seconds: Double) {
        guard isActive else {
            lastNet = nil
            return
        }
        let bytes = reader.netBytes()
        if let lastNet {
            let delta = Stats.netDelta(from: lastNet, to: bytes)
            download = Stats.rate(from: 0, to: delta.received, seconds: seconds)
            upload = Stats.rate(from: 0, to: delta.sent, seconds: seconds)
            downloadHistory.append(download)
            persist(download, .netDown)
            uploadHistory.append(upload)
            persist(upload, .netUp)
            totalReceived += delta.received
            totalSent += delta.sent
        }
        lastNet = bytes
        if detailMetrics.contains(.network) { networkDetails = reader.networkDetails() }
    }

    private func sampleBattery(_ isActive: Bool) {
        guard isActive, let reading = reader.battery() else { return }  // a failed read keeps the last value
        battery = reading
        batteryHistory.append(reading.charge)
        persist(reading.charge, .battery)
    }
}
