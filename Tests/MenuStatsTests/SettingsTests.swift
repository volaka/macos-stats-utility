import AppKit
import Foundation
import Testing
@testable import MenuStatsCore

private func freshDefaults() -> UserDefaults {
    UserDefaults(suiteName: UUID().uuidString)!
}

@MainActor private func makeSettings() -> Settings {
    Settings(defaults: freshDefaults())
}

@MainActor @Test func defaultsEnableAllButBattery() {
    #expect(makeSettings().visible == [.cpu, .gpu, .memory, .disk, .network])
    #expect(makeSettings().interval == 2)
}

@MainActor @Test func settingsPersistAcrossInstances() {
    let store = freshDefaults()
    let settings = Settings(defaults: store)
    settings.setEnabled(false, for: .gpu)
    settings.interval = 5
    let other = Settings(defaults: store)
    #expect(!other.enabled.contains(.gpu))
    #expect(other.interval == 5)
}

@MainActor @Test func lastVisibleItemCannotBeDisabled() {
    let settings = makeSettings()
    for metric in [Metric.cpu, .gpu, .memory, .disk] { settings.setEnabled(false, for: metric) }
    #expect(!settings.canDisable(.network))
    settings.setEnabled(false, for: .network)
    #expect(settings.visible == [.network])
}

@MainActor @Test func batteryDoesNotCountWhenUnavailable() {
    let settings = Settings(defaults: freshDefaults(), available: Set(Metric.allCases).subtracting([.battery]))
    settings.setEnabled(true, for: .battery)
    for metric in [Metric.cpu, .gpu, .memory, .disk] { settings.setEnabled(false, for: metric) }
    #expect(!settings.canDisable(.network))
    #expect(settings.visible == [.network])
}

@MainActor @Test func storedOnlyBatteryOnDesktopFallsBackToDefaults() {
    let store = freshDefaults()
    store.set(["battery"], forKey: "enabledMetrics")
    let settings = Settings(defaults: store, available: Set(Metric.allCases).subtracting([.battery]))
    #expect(settings.visible == [.cpu, .gpu, .memory, .disk, .network])
}

@MainActor @Test func invalidIntervalFallsBackToTwo() {
    let store = freshDefaults()
    store.set(3.0, forKey: "updateInterval")
    #expect(Settings(defaults: store).interval == 2)
}

@Test func metricTitlesAndOrder() {
    #expect(Metric.allCases.map(\.title) == ["CPU", "GPU", "Memory", "Disk", "Network", "Battery"])
    #expect(Metric.allCases.filter(\.defaultEnabled) == [.cpu, .gpu, .memory, .disk, .network])
}

@Test func everyMetricSymbolResolves() {
    for metric in Metric.allCases {
        #expect(NSImage(systemSymbolName: metric.symbol, accessibilityDescription: nil) != nil, "\(metric.symbol)")
    }
}

@MainActor @Test func intervalSetterClampsInvalidValues() {
    let store = freshDefaults()
    let settings = Settings(defaults: store)
    settings.interval = 5
    #expect(settings.interval == 5)
    settings.interval = 3
    #expect(settings.interval == 2)
    #expect(store.double(forKey: "updateInterval") == 2)
}

@MainActor @Test func fallbackVisibleItemCanBeTurnedOff() {
    let store = freshDefaults()
    store.set(["battery"], forKey: "enabledMetrics")
    let settings = Settings(defaults: store, available: Set(Metric.allCases).subtracting([.battery]))
    settings.setEnabled(false, for: .cpu)
    #expect(settings.visible == [.gpu, .memory, .disk, .network])
}

@MainActor @Test func retentionDefaultsToOneDayAndClamps() {
    let store = freshDefaults()
    let settings = Settings(defaults: store)
    #expect(settings.retention == 86400)
    settings.retention = 1234
    #expect(settings.retention == 86400)
    settings.retention = 3600
    #expect(settings.retention == 3600)
    #expect(store.double(forKey: "historyRetention") == 3600)
    #expect(Settings(defaults: store).retention == 3600)
    store.set(99.0, forKey: "historyRetention")
    #expect(Settings(defaults: store).retention == 86400)
}
