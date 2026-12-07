import Foundation
import Observation

/// Samples the system at `Settings.interval`; only visible metrics and open detail popups are read.
@MainActor @Observable
public final class Monitor {
    public static let historyLength = 120
    private static let volumeRefreshSeconds = 30.0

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
    @ObservationIgnored private var lastNet: NetBytes?
    @ObservationIgnored private var volumesRead = false
    @ObservationIgnored private var volumeSeconds = 0.0

    public init(
        settings: Settings,
        reader: any SystemReading = LiveSystemReader(),
        pageSize: UInt64 = UInt64(getpagesize()),
        memoryTotal: UInt64 = ProcessInfo.processInfo.physicalMemory
    ) {
        self.settings = settings
        self.reader = reader
        self.pageSize = pageSize
        self.memoryTotal = memoryTotal
    }

    public func start() {
        guard task == nil else { return }
        task = Task { [weak self] in
            let clock = ContinuousClock()
            var last = clock.now
            while !Task.isCancelled {
                guard let self else { return }
                let now = clock.now
                self.sample(elapsed: (now - last) / .seconds(1))
                last = now
                let interval = self.settings.interval
                try? await clock.sleep(for: .seconds(interval))
            }
        }
    }

    public func refreshVolumes() {
        volumes = reader.volumes()
        volumesRead = true
        volumeSeconds = 0
    }

    func sample(elapsed seconds: Double) {
        let active = Set(settings.visible).union(detailMetrics)
        sampleCPU(active.contains(.cpu), seconds: seconds)
        sampleGPU(active.contains(.gpu))
        sampleMemory(active.contains(.memory))
        sampleDisk(active.contains(.disk), seconds: seconds)
        sampleNetwork(active.contains(.network), seconds: seconds)
        sampleBattery(active.contains(.battery))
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
        gpu = reader.gpu()
        if let stats = gpu?.stats { gpuHistory.append(stats.utilization) }
    }

    private func sampleMemory(_ isActive: Bool) {
        guard isActive else { return }
        if let pages = reader.memoryPages() {
            memory = Stats.memoryBreakdown(pages, pageSize: pageSize)
            if memoryTotal > 0 { memoryHistory.append(Double(memory.used) / Double(memoryTotal)) }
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
            diskWriteHistory.append(diskWrite)
        }
        lastDisk = bytes

        volumeSeconds += seconds
        if !volumesRead || detailMetrics.contains(.disk) || volumeSeconds >= Self.volumeRefreshSeconds {
            refreshVolumes()
        }
    }

    private func sampleNetwork(_ isActive: Bool, seconds: Double) {
        guard isActive else {
            lastNet = nil
            return
        }
        let bytes = reader.netBytes()
        if let lastNet {
            download = Stats.rate(from: lastNet.received, to: bytes.received, seconds: seconds)
            upload = Stats.rate(from: lastNet.sent, to: bytes.sent, seconds: seconds)
            downloadHistory.append(download)
            uploadHistory.append(upload)
            if bytes.received >= lastNet.received { totalReceived += bytes.received - lastNet.received }
            if bytes.sent >= lastNet.sent { totalSent += bytes.sent - lastNet.sent }
        }
        lastNet = bytes
        if detailMetrics.contains(.network) { networkDetails = reader.networkDetails() }
    }

    private func sampleBattery(_ isActive: Bool) {
        guard isActive else { return }
        battery = reader.battery()
        if let battery { batteryHistory.append(battery.charge) }
    }
}
