import Testing
@testable import MenuStatsCore

@Test func memoryBreakdownMatchesActivityMonitor() {
    let pages = MemoryPages(internal: 1_000, purgeable: 100, wired: 200, compressed: 50, external: 300)
    let breakdown = Stats.memoryBreakdown(pages, pageSize: 10)
    #expect(breakdown == MemoryBreakdown(app: 9_000, wired: 2_000, compressed: 500, cached: 4_000, used: 11_500))
}

@Test func memoryPressureLevels() {
    #expect(Stats.memoryPressure(level: 1) == .normal)
    #expect(Stats.memoryPressure(level: 2) == .warning)
    #expect(Stats.memoryPressure(level: 4) == .critical)
    #expect(Stats.memoryPressure(level: 0) == .normal)
}

@Test func readSwapReturnsValue() { #expect(Stats.readSwap() != nil) }
