import Darwin

public struct MemoryPages: Equatable, Sendable {
    public var `internal`: UInt64
    public var purgeable: UInt64
    public var wired: UInt64
    public var compressed: UInt64

    public init(internal: UInt64, purgeable: UInt64, wired: UInt64, compressed: UInt64) {
        self.internal = `internal`
        self.purgeable = purgeable
        self.wired = wired
        self.compressed = compressed
    }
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
            compressed: UInt64(info.compressor_page_count)
        )
    }
}
