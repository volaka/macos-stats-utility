import Darwin

public struct CPUTicks: Equatable, Sendable {
    public var user: UInt64
    public var system: UInt64
    public var idle: UInt64
    public var nice: UInt64

    public var busy: UInt64 { user + system + nice }
    public var total: UInt64 { busy + idle }

    public init(user: UInt64, system: UInt64, idle: UInt64, nice: UInt64) {
        self.user = user
        self.system = system
        self.idle = idle
        self.nice = nice
    }
}

public struct CPULoad: Equatable, Sendable {
    public var total: Double
    public var user: Double
    public var system: Double
    public var idle: Double

    public static let zero = CPULoad(total: 0, user: 0, system: 0, idle: 0)

    public init(total: Double, user: Double, system: Double, idle: Double) {
        self.total = total
        self.user = user
        self.system = system
        self.idle = idle
    }
}

/// Core counts per performance level. On Apple Silicon `host_processor_info` lists the
/// efficiency cores first, then the performance cores.
public struct CoreLayout: Equatable, Sendable {
    public var performance: Int
    public var efficiency: Int

    public init(performance: Int, efficiency: Int) {
        self.performance = performance
        self.efficiency = efficiency
    }
}

public enum Stats {}

extension Stats {
    public static func cpuLoad(from old: CPUTicks, to new: CPUTicks) -> CPULoad {
        // Tick counters are 32-bit and wrap; skip the sample instead of trapping on underflow.
        guard new.user >= old.user, new.system >= old.system, new.idle >= old.idle, new.nice >= old.nice,
              new.total > old.total else { return .zero }
        let elapsed = Double(new.total - old.total)
        let user = Double((new.user - old.user) + (new.nice - old.nice))
        let system = Double(new.system - old.system)
        return CPULoad(
            total: Double(new.busy - old.busy) / elapsed,
            user: user / elapsed,
            system: system / elapsed,
            idle: Double(new.idle - old.idle) / elapsed
        )
    }

    public static func coreLoads(from old: [CPUTicks], to new: [CPUTicks]) -> [Double] {
        guard old.count == new.count else { return [] }
        return zip(old, new).map { cpuLoad(from: $0, to: $1).total }
    }

    public static func readCPUTicks() -> CPUTicks? {
        var info = host_cpu_load_info()
        var count = mach_msg_type_number_t(MemoryLayout<host_cpu_load_info>.size / MemoryLayout<integer_t>.size)
        let result = withUnsafeMutablePointer(to: &info) {
            $0.withMemoryRebound(to: integer_t.self, capacity: Int(count)) {
                host_statistics(mach_host_self(), HOST_CPU_LOAD_INFO, $0, &count)
            }
        }
        guard result == KERN_SUCCESS else { return nil }
        return CPUTicks(
            user: UInt64(info.cpu_ticks.0), system: UInt64(info.cpu_ticks.1),
            idle: UInt64(info.cpu_ticks.2), nice: UInt64(info.cpu_ticks.3)
        )
    }

    public static func readCoreTicks() -> [CPUTicks] {
        var cpuCount: natural_t = 0
        var info: processor_info_array_t?
        var infoCount: mach_msg_type_number_t = 0
        let result = host_processor_info(mach_host_self(), PROCESSOR_CPU_LOAD_INFO, &cpuCount, &info, &infoCount)
        guard result == KERN_SUCCESS, let info else { return [] }
        defer {
            vm_deallocate(mach_task_self_, vm_address_t(UInt(bitPattern: info)),
                          vm_size_t(infoCount) * vm_size_t(MemoryLayout<integer_t>.stride))
        }

        let stride = Int(CPU_STATE_MAX)
        return (0..<Int(cpuCount)).map { core in
            func ticks(_ state: Int32) -> UInt64 {
                // Per-core counters are 32-bit values that may be reported as negative once wrapped.
                UInt64(UInt32(bitPattern: info[core * stride + Int(state)]))
            }
            return CPUTicks(user: ticks(CPU_STATE_USER), system: ticks(CPU_STATE_SYSTEM),
                            idle: ticks(CPU_STATE_IDLE), nice: ticks(CPU_STATE_NICE))
        }
    }

    public static func readCoreLayout() -> CoreLayout? {
        guard let performance = sysctlInt("hw.perflevel0.logicalcpu"),
              let efficiency = sysctlInt("hw.perflevel1.logicalcpu") else { return nil }
        return CoreLayout(performance: performance, efficiency: efficiency)
    }

    private static func sysctlInt(_ name: String) -> Int? {
        var value: Int32 = 0
        var size = MemoryLayout<Int32>.size
        guard sysctlbyname(name, &value, &size, nil, 0) == 0 else { return nil }
        return Int(value)
    }
}
