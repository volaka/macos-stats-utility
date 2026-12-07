import Testing
@testable import MenuStatsCore

@Test func gpuStatsParsePercentages() {
    let stats = Stats.gpuStats(from: [
        "Device Utilization %": 42, "Renderer Utilization %": 40, "Tiler Utilization %": 12.5
    ])
    #expect(stats == GPUStats(utilization: 0.42, renderer: 0.40, tiler: 0.125))
}

@Test func gpuStatsClampAndRequireDeviceUtilization() {
    #expect(Stats.gpuStats(from: ["Device Utilization %": 140])?.utilization == 1)
    #expect(Stats.gpuStats(from: ["Renderer Utilization %": 10]) == nil)
    #expect(Stats.gpuStats(from: [:]) == nil)
}

@Test(.requiresRealHardware) func readGPUOnAppleSiliconHasStats() throws {
    #if arch(arm64)
    #expect(try #require(Stats.readGPU()).stats != nil)
    #endif
}
