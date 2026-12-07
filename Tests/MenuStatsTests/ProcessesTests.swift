import Testing
import Foundation
@testable import MenuStatsCore

@Test func topProcessesRankByCPUShare() {
    let prev: [Int32: ProcessTimes] = [1: .init(name: "a", cpuNanos: 0), 2: .init(name: "b", cpuNanos: 0)]
    let cur: [Int32: ProcessTimes] = [
        1: .init(name: "a", cpuNanos: 500_000_000), 2: .init(name: "b", cpuNanos: 1_500_000_000)
    ]
    let top = Stats.topProcesses(previous: prev, current: cur, elapsedNanos: 1_000_000_000, limit: 1)
    #expect(top == [ProcessCPU(pid: 2, name: "b", usage: 1.5)])
}

@Test func topProcessesSkipNewExitedAndReusedPIDs() {
    let prev: [Int32: ProcessTimes] = [1: .init(name: "a", cpuNanos: 900), 3: .init(name: "gone", cpuNanos: 5)]
    let cur: [Int32: ProcessTimes] = [1: .init(name: "a", cpuNanos: 100), 2: .init(name: "new", cpuNanos: 50)]
    #expect(Stats.topProcesses(previous: prev, current: cur, elapsedNanos: 1_000).isEmpty)
}

@Test func topProcessesSkipRenamedPIDs() {
    let prev: [Int32: ProcessTimes] = [1: .init(name: "a", cpuNanos: 0)]
    let cur: [Int32: ProcessTimes] = [1: .init(name: "b", cpuNanos: 500)]
    #expect(Stats.topProcesses(previous: prev, current: cur, elapsedNanos: 1_000).isEmpty)
}

@Test func topProcessesIsEmptyForZeroElapsed() {
    let prev: [Int32: ProcessTimes] = [1: .init(name: "a", cpuNanos: 0)]
    let cur: [Int32: ProcessTimes] = [1: .init(name: "a", cpuNanos: 500)]
    #expect(Stats.topProcesses(previous: prev, current: cur, elapsedNanos: 0).isEmpty)
}

@Test func readProcessTimesIncludesThisProcess() {
    #expect(Stats.readProcessTimes()[getpid()] != nil)
}

// A fresh CI VM runs mostly system processes, which an unprivileged reader cannot see.
@Test(.requiresRealHardware) func readProcessTimesCoversMostRunningProcesses() {
    let listed = Int(proc_listallpids(nil, 0))
    let times = Stats.readProcessTimes()
    // Some processes are unreadable without privileges, but a truncated PID list would keep far fewer.
    #expect(listed > 0)
    #expect(times.count * 2 >= listed)
}
