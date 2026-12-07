import Darwin

public struct MemoryPages: Equatable, Sendable {
    public var `internal`: UInt64
    public var purgeable: UInt64
    public var wired: UInt64
    public var compressed: UInt64
    /// File-backed pages (`external_page_count`).
    public var external: UInt64

    public init(internal: UInt64, purgeable: UInt64, wired: UInt64, compressed: UInt64, external: UInt64) {
        self.internal = `internal`
        self.purgeable = purgeable
        self.wired = wired
        self.compressed = compressed
        self.external = external
    }
}

public struct MemoryBreakdown: Equatable, Sendable {
    public var app: UInt64
    public var wired: UInt64
    public var compressed: UInt64
    public var cached: UInt64
    public var used: UInt64

    public init(app: UInt64, wired: UInt64, compressed: UInt64, cached: UInt64, used: UInt64) {
        self.app = app
        self.wired = wired
        self.compressed = compressed
        self.cached = cached
        self.used = used
    }
}

public struct Swap: Equatable, Sendable {
    public var used: UInt64
    public var total: UInt64

    public init(used: UInt64, total: UInt64) {
        self.used = used
        self.total = total
    }
}

public enum MemoryPressure: Sendable {
    case normal, warning, critical
}

extension Stats {
    /// Same definition as Activity Monitor's "Memory Used": app memory + wired + compressed.
    public static func memoryUsed(_ pages: MemoryPages, pageSize: UInt64) -> UInt64 {
        let appMemory = pages.internal > pages.purgeable ? pages.internal - pages.purgeable : 0
        return (appMemory + pages.wired + pages.compressed) * pageSize
    }

    public static func readMemoryPages() -> MemoryPages? {
        var info = vm_statistics64()
        var count = mach_msg_type_number_t(MemoryLayout<vm_statistics64>.size / MemoryLayout<integer_t>.size)
        let result = withUnsafeMutablePointer(to: &info) {
            $0.withMemoryRebound(to: integer_t.self, capacity: Int(count)) {
                host_statistics64(mach_host_self(), HOST_VM_INFO64, $0, &count)
            }
        }
        guard result == KERN_SUCCESS else { return nil }

        return MemoryPages(
            internal: UInt64(info.internal_page_count),
            purgeable: UInt64(info.purgeable_count),
            wired: UInt64(info.wire_count),
            compressed: UInt64(info.compressor_page_count),
            external: UInt64(info.external_page_count)
        )
    }

    public static func memoryBreakdown(_ pages: MemoryPages, pageSize: UInt64) -> MemoryBreakdown {
        let app = pages.internal > pages.purgeable ? pages.internal - pages.purgeable : 0
        return MemoryBreakdown(
            app: app * pageSize,
            wired: pages.wired * pageSize,
            compressed: pages.compressed * pageSize,
            cached: (pages.external + pages.purgeable) * pageSize,
            used: (app + pages.wired + pages.compressed) * pageSize
        )
    }

    public static func readSwap() -> Swap? {
        var usage = xsw_usage()
        var size = MemoryLayout<xsw_usage>.size
        guard sysctlbyname("vm.swapusage", &usage, &size, nil, 0) == 0 else { return nil }
        return Swap(used: usage.xsu_used, total: usage.xsu_total)
    }

    public static func memoryPressure(level: Int32) -> MemoryPressure {
        switch level {
        case 2: .warning
        case 4: .critical
        default: .normal
        }
    }

    public static func readMemoryPressure() -> MemoryPressure {
        var level: Int32 = 0
        var size = MemoryLayout<Int32>.size
        guard sysctlbyname("kern.memorystatus_vm_pressure_level", &level, &size, nil, 0) == 0 else { return .normal }
        return memoryPressure(level: level)
    }
}
