import Testing
import Foundation
@testable import MenuStatsCore

@Test func memoryUsedMatchesActivityMonitor() {
    let pages = MemoryPages(internal: 1_000, purgeable: 100, wired: 200, compressed: 50, external: 0)
    #expect(Stats.memoryUsed(pages, pageSize: 16_384) == 1_150 * 16_384)
}

@Test func networkRateIsBytesPerSecond() {
    #expect(Stats.rate(from: 1_000, to: 6_000, seconds: 5) == 1_000)
}

@Test func networkRateIsZeroWhenCounterResets() {
    #expect(Stats.rate(from: 6_000, to: 1_000, seconds: 5) == 0)
}

@Test func batteryIsParsedFromSmartBatteryProperties() throws {
    let properties: [String: Any] = [
        "CurrentCapacity": 87, "MaxCapacity": 100, "IsCharging": true, "ExternalConnected": true,
        "AppleRawMaxCapacity": 5_231, "DesignCapacity": 6_249,
        "CycleCount": 180, "Temperature": 3_107
    ]
    let battery = try #require(Stats.battery(from: properties))
    #expect(battery.charge == 0.87)
    #expect(battery.isCharging)
    #expect(battery.isPluggedIn)
    #expect(abs(try #require(battery.health) - 0.837) < 0.001)
    #expect(battery.cycles == 180)
    #expect(battery.temperature == 31.07)
}

/// The shape of `AppleSmartBattery` on macOS 27: capacities only inside `BatteryData`.
@Test func batteryIsParsedFromNestedBatteryData() throws {
    let properties: [String: Any] = [
        "CurrentCapacity": 62, "MaxCapacity": 100, "IsCharging": true, "ExternalConnected": true,
        "CycleCount": 186,
        "BatteryData": [
            "CurrentCapacity": 62, "MaxCapacity": 100,
            "AppleRawMaxCapacity": 4_986, "DesignCapacity": 6_249, "Temperature": 3_200
        ]
    ]
    let battery = try #require(Stats.battery(from: properties))
    #expect(battery.charge == 0.62)
    #expect(battery.isCharging)
    #expect(battery.isPluggedIn)
    #expect(abs(try #require(battery.health) - 0.798) < 0.001)
    #expect(battery.cycles == 186)
    #expect(battery.temperature == 32)
}

@Test func batteryPrefersTopLevelValues() {
    let properties: [String: Any] = [
        "CurrentCapacity": 50, "MaxCapacity": 100,
        "BatteryData": ["CurrentCapacity": 10, "MaxCapacity": 100]
    ]
    #expect(Stats.battery(from: properties)?.charge == 0.5)
}

@Test func batteryWithOnlyAChargeLevelIsStillShown() throws {
    let battery = try #require(Stats.battery(from: ["CurrentCapacity": 40, "MaxCapacity": 100]))
    #expect(battery.charge == 0.4)
    #expect(battery.health == nil)
    #expect(battery.cycles == nil)
    #expect(battery.temperature == nil)
}

@Test func batteryHealthIsMissingWhenDesignCapacityIsZero() throws {
    let properties: [String: Any] = [
        "CurrentCapacity": 40, "MaxCapacity": 100, "AppleRawMaxCapacity": 5_000, "DesignCapacity": 0
    ]
    #expect(try #require(Stats.battery(from: properties)).health == nil)
}

@Test func batteryIsNilWithoutBatteryProperties() {
    #expect(Stats.battery(from: [:]) == nil)
    #expect(Stats.battery(from: ["BatteryData": ["DesignCapacity": 6_249]]) == nil)
    #expect(Stats.battery(from: ["CurrentCapacity": 40, "MaxCapacity": 0]) == nil)
}

@Test func batteryPackFillsOnlyWhatBatteryDataLacks() throws {
    let merged = Stats.addingBatteryPack(
        ["Temperature": 3_200, "DesignCapacity": 1],
        to: ["CurrentCapacity": 40, "MaxCapacity": 100,
             "BatteryData": ["AppleRawMaxCapacity": 5_000, "DesignCapacity": 10_000]]
    )
    let battery = try #require(Stats.battery(from: merged))
    #expect(battery.temperature == 32)
    #expect(battery.health == 0.5)
}

@Test(.requiresRealHardware, .enabled(if: !Stats.readBatteryProperties().isEmpty))
func liveBatteryIsReadable() throws {
    let battery = try #require(Stats.battery(from: Stats.readBatteryProperties()))
    #expect((0...1).contains(battery.charge))
    if let health = battery.health { #expect((0.3...1.2).contains(health)) }
    if let temperature = battery.temperature { #expect((0.0...80).contains(temperature)) }
}

@Test func historyKeepsOnlyTheNewestValues() {
    var history = History(limit: 3)
    for value in [1.0, 2, 3, 4] { history.append(value) }
    #expect(history.values == [2, 3, 4])
}

@Test func systemReadersReturnPlausibleValues() throws {
    let ticks = try #require(Stats.readCPUTicks())
    #expect(ticks.total > ticks.busy)

    let pages = try #require(Stats.readMemoryPages())
    let used = Stats.memoryUsed(pages, pageSize: UInt64(getpagesize()))
    #expect(used > 0 && used < ProcessInfo.processInfo.physicalMemory)
}

@Test func memoryUsedTreatsExcessPurgeableAsZeroAppMemory() {
    let pages = MemoryPages(internal: 100, purgeable: 200, wired: 10, compressed: 5, external: 0)
    #expect(Stats.memoryUsed(pages, pageSize: 16_384) == 15 * 16_384)
}

@Test func batterySymbolFollowsChargeLevel() {
    func battery(charge: Double, isCharging: Bool = false) -> Battery {
        Battery(charge: charge, isCharging: isCharging, isPluggedIn: isCharging,
                health: 1, cycles: 0, temperature: 0)
    }
    #expect(battery(charge: 0.08).symbol == "battery.0percent")
    #expect(battery(charge: 0.6).symbol == "battery.50percent")
    #expect(battery(charge: 0.9).symbol == "battery.100percent")
    #expect(battery(charge: 0.3, isCharging: true).symbol == "battery.100percent.bolt")
}

@Test func batteryTakesBothCapacitiesFromTheSameDictionary() {
    // A raw mAh `CurrentCapacity` at the top level must not be divided by the nested percentage maximum.
    let properties: [String: Any] = [
        "CurrentCapacity": 3_000,
        "BatteryData": ["CurrentCapacity": 60, "MaxCapacity": 100]
    ]
    #expect(Stats.battery(from: properties)?.charge == 0.6)
}

@Test func batteryChargeIsClampedToAFullBattery() {
    #expect(Stats.battery(from: ["CurrentCapacity": 101, "MaxCapacity": 100])?.charge == 1)
    #expect(Stats.battery(from: ["CurrentCapacity": -1, "MaxCapacity": 100])?.charge == 0)
}
