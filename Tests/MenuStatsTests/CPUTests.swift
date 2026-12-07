import Testing
import Foundation
@testable import MenuStatsCore

@Test func cpuLoadSplitsUserAndSystem() {
    let old = CPUTicks(user: 100, system: 50, idle: 800, nice: 50)
    let new = CPUTicks(user: 120, system: 60, idle: 870, nice: 50)
    let load = Stats.cpuLoad(from: old, to: new)
    #expect(load.total == 0.3)
    #expect(load.user == 0.2)
    #expect(load.system == 0.1)
    #expect(load.idle == 0.7)
}

@Test func cpuLoadIsZeroWhenCountersWrap() {
    #expect(Stats.cpuLoad(from: CPUTicks(user: 100, system: 0, idle: 900, nice: 0),
                          to: CPUTicks(user: 50, system: 0, idle: 1_000, nice: 0)) == .zero)
}

@Test func cpuLoadIsZeroWhenNoTicksElapsed() {
    let ticks = CPUTicks(user: 10, system: 10, idle: 80, nice: 0)
    #expect(Stats.cpuLoad(from: ticks, to: ticks) == .zero)
}

@Test func coreLoadsAreEmptyWhenCoreCountChanges() {
    let tick = CPUTicks(user: 1, system: 1, idle: 1, nice: 0)
    #expect(Stats.coreLoads(from: [tick], to: [tick, tick]).isEmpty)
}

@Test func coreLoadsAreTotalPerCore() {
    let old = CPUTicks(user: 0, system: 0, idle: 0, nice: 0)
    let new = CPUTicks(user: 25, system: 25, idle: 50, nice: 0)
    #expect(Stats.coreLoads(from: [old, old], to: [new, old]) == [0.5, 0])
}

@Test func readCoreTicksMatchesProcessorCount() {
    #expect(Stats.readCoreTicks().count == ProcessInfo.processInfo.processorCount)
}

@Test(.requiresRealHardware) func coreLayoutMatchesProcessorCountWhenPresent() {
    if let layout = Stats.readCoreLayout() {
        #expect(layout.performance + layout.efficiency == ProcessInfo.processInfo.processorCount)
    }
}
