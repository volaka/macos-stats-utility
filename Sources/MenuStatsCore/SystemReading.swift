import Foundation

/// Source of raw system readings; injectable so the sampler can be tested without touching the OS.
@MainActor
public protocol SystemReading {
    func cpuTicks() -> CPUTicks?
    func coreTicks() -> [CPUTicks]
    func coreLayout() -> CoreLayout?
    func processTimes() -> [Int32: ProcessTimes]
    func memoryPages() -> MemoryPages?
    func swap() -> Swap?
    func memoryPressure() -> MemoryPressure
    func gpu() -> GPUReading?
    func diskBytes() -> DiskBytes
    /// May take as long as the slowest disk, so it must not hold the main actor while it waits.
    func volumes() async -> [Volume]
    /// Cumulative counters per physical interface, keyed by BSD name.
    func netBytes() -> [String: NetBytes]
    func networkDetails() -> NetworkDetails?
    func battery() -> Battery?
}

public struct LiveSystemReader: SystemReading {
    /// A queue of its own, so a disk that stops answering never ties up Swift's shared threads.
    private static let volumeQueue = DispatchQueue(label: "com.volaka.menustats.volumes", qos: .userInitiated)

    public init() {}

    public func cpuTicks() -> CPUTicks? { Stats.readCPUTicks() }
    public func coreTicks() -> [CPUTicks] { Stats.readCoreTicks() }
    public func coreLayout() -> CoreLayout? { Stats.readCoreLayout() }
    public func processTimes() -> [Int32: ProcessTimes] { Stats.readProcessTimes() }
    public func memoryPages() -> MemoryPages? { Stats.readMemoryPages() }
    public func swap() -> Swap? { Stats.readSwap() }
    public func memoryPressure() -> MemoryPressure { Stats.readMemoryPressure() }
    public func gpu() -> GPUReading? { Stats.readGPU() }
    public func diskBytes() -> DiskBytes { Stats.readDiskBytes() }
    public func volumes() async -> [Volume] {
        await withCheckedContinuation { continuation in
            Self.volumeQueue.async { continuation.resume(returning: Stats.readVolumes()) }
        }
    }
    public func netBytes() -> [String: NetBytes] { Stats.readNetBytes() }
    public func networkDetails() -> NetworkDetails? { Stats.readNetworkDetails() }
    public func battery() -> Battery? { Stats.battery(from: Stats.readBatteryProperties()) }
}
