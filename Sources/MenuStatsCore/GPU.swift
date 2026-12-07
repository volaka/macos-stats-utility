import Foundation
import IOKit

public struct GPUStats: Equatable, Sendable {
    /// Fractions in 0...1.
    public var utilization: Double
    public var renderer: Double?
    public var tiler: Double?

    public init(utilization: Double, renderer: Double?, tiler: Double?) {
        self.utilization = utilization
        self.renderer = renderer
        self.tiler = tiler
    }
}

public struct GPUReading: Equatable, Sendable {
    public var name: String
    public var stats: GPUStats?

    public init(name: String, stats: GPUStats?) {
        self.name = name
        self.stats = stats
    }
}

extension Stats {
    public static func gpuStats(from performanceStatistics: [String: Any]) -> GPUStats? {
        func fraction(_ key: String) -> Double? {
            guard let number = performanceStatistics[key] as? NSNumber else { return nil }
            return min(max(number.doubleValue, 0), 100) / 100
        }
        guard let utilization = fraction("Device Utilization %") else { return nil }
        return GPUStats(
            utilization: utilization,
            renderer: fraction("Renderer Utilization %"),
            tiler: fraction("Tiler Utilization %")
        )
    }

    /// Returns the first accelerator with parsable statistics, else the first accelerator without stats.
    public static func readGPU() -> GPUReading? {
        var iterator: io_iterator_t = 0
        guard IOServiceGetMatchingServices(kIOMainPortDefault, IOServiceMatching("IOAccelerator"), &iterator)
                == KERN_SUCCESS else { return nil }
        defer { IOObjectRelease(iterator) }

        var fallback: GPUReading?
        while case let service = IOIteratorNext(iterator), service != 0 {
            defer { IOObjectRelease(service) }
            let name = gpuName(service) ?? "GPU"
            let statistics = registryProperty(service, "PerformanceStatistics") as? [String: Any]
            if let stats = statistics.flatMap({ gpuStats(from: $0) }) {
                return GPUReading(name: name, stats: stats)
            }
            fallback = fallback ?? GPUReading(name: name, stats: nil)
        }
        return fallback
    }

    static func registryProperty(_ entry: io_registry_entry_t, _ key: String) -> Any? {
        IORegistryEntryCreateCFProperty(entry, key as CFString, kCFAllocatorDefault, 0)?.takeRetainedValue()
    }

    private static func gpuName(_ service: io_registry_entry_t) -> String? {
        switch registryProperty(service, "model") {
        case let name as String: name
        case let data as Data: String(bytes: data.prefix { $0 != 0 }, encoding: .utf8)
        default: nil
        }
    }
}
