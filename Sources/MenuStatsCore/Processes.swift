import Darwin

public struct ProcessCPU: Equatable, Sendable, Identifiable {
    public var pid: Int32
    public var name: String
    /// Fraction of one core; 1.5 means one and a half cores busy.
    public var usage: Double
    public var id: Int32 { pid }

    public init(pid: Int32, name: String, usage: Double) {
        self.pid = pid
        self.name = name
        self.usage = usage
    }
}

public struct ProcessTimes: Sendable {
    public var name: String
    public var cpuNanos: UInt64

    public init(name: String, cpuNanos: UInt64) {
        self.name = name
        self.cpuNanos = cpuNanos
    }
}

extension Stats {
    public static func topProcesses(
        previous: [Int32: ProcessTimes], current: [Int32: ProcessTimes],
        elapsedNanos: UInt64, limit: Int = 5
    ) -> [ProcessCPU] {
        guard elapsedNanos > 0, limit > 0 else { return [] }
        var result: [ProcessCPU] = []
        for (pid, now) in current {
            // New processes have no baseline; a decreased counter or changed name means the PID was reused.
            guard let before = previous[pid], before.name == now.name, now.cpuNanos > before.cpuNanos else { continue }
            let usage = Double(now.cpuNanos - before.cpuNanos) / Double(elapsedNanos)
            result.append(ProcessCPU(pid: pid, name: now.name, usage: usage))
        }
        result.sort { $0.usage != $1.usage ? $0.usage > $1.usage : $0.pid < $1.pid }
        return Array(result.prefix(limit))
    }

    public static func readProcessTimes() -> [Int32: ProcessTimes] {
        let capacity = Int(proc_listallpids(nil, 0))
        guard capacity > 0 else { return [:] }
        var pids = [Int32](repeating: 0, count: capacity + 64)
        // proc_listallpids returns a PID count, not a byte count.
        let listed = proc_listallpids(&pids, Int32(pids.count * MemoryLayout<Int32>.size))
        guard listed > 0 else { return [:] }

        var timebase = mach_timebase_info_data_t()
        mach_timebase_info(&timebase)
        let numer = UInt64(timebase.numer)
        let denom = UInt64(max(timebase.denom, 1))

        var result: [Int32: ProcessTimes] = [:]
        var nameBuffer = [CChar](repeating: 0, count: 256)
        for pid in pids.prefix(Int(listed)) where pid > 0 {
            var usage = rusage_info_v4()
            let status = withUnsafeMutablePointer(to: &usage) {
                $0.withMemoryRebound(to: rusage_info_t?.self, capacity: 1) {
                    proc_pid_rusage(pid, RUSAGE_INFO_V4, $0)
                }
            }
            guard status == 0 else { continue }  // no privileges for this process
            let ticks = usage.ri_user_time &+ usage.ri_system_time
            let nanos = ticks.multipliedFullWidth(by: numer)
            let (quotient, _) = denom.dividingFullWidth(nanos)
            nameBuffer[0] = 0
            proc_name(pid, &nameBuffer, UInt32(nameBuffer.count))
            let name = String(cString: nameBuffer)
            result[pid] = ProcessTimes(name: name.isEmpty ? "pid \(pid)" : name, cpuNanos: quotient)
        }
        return result
    }
}
