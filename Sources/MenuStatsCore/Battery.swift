import Foundation
import IOKit

public struct Battery: Equatable, Sendable {
    public var charge: Double
    public var isCharging: Bool
    public var isPluggedIn: Bool
    public var health: Double
    public var cycles: Int
    public var temperature: Double

    public init(charge: Double, isCharging: Bool, isPluggedIn: Bool, health: Double, cycles: Int, temperature: Double) {
        self.charge = charge
        self.isCharging = isCharging
        self.isPluggedIn = isPluggedIn
        self.health = health
        self.cycles = cycles
        self.temperature = temperature
    }

    /// SF Symbols only has a bolt variant for the full battery.
    public var symbol: String {
        if isCharging { return "battery.100percent.bolt" }
        return "battery.\(Int((charge * 4).rounded()) * 25)percent"
    }
}

extension Stats {
    /// Health uses the raw capacities because `MaxCapacity` is always 100 on Apple Silicon.
    public static func battery(from properties: [String: Any]) -> Battery? {
        guard let current = properties["CurrentCapacity"] as? Int,
              let max = properties["MaxCapacity"] as? Int, max > 0,
              let rawMax = properties["AppleRawMaxCapacity"] as? Int,
              let design = properties["DesignCapacity"] as? Int, design > 0
        else { return nil }

        return Battery(
            charge: Double(current) / Double(max),
            isCharging: properties["IsCharging"] as? Bool ?? false,
            isPluggedIn: properties["ExternalConnected"] as? Bool ?? false,
            health: Double(rawMax) / Double(design),
            cycles: properties["CycleCount"] as? Int ?? 0,
            temperature: Double(properties["Temperature"] as? Int ?? 0) / 100
        )
    }

    public static func readBatteryProperties() -> [String: Any] {
        let service = IOServiceGetMatchingService(kIOMainPortDefault, IOServiceMatching("AppleSmartBattery"))
        guard service != 0 else { return [:] }
        defer { IOObjectRelease(service) }

        var properties: Unmanaged<CFMutableDictionary>?
        guard IORegistryEntryCreateCFProperties(service, &properties, kCFAllocatorDefault, 0) == KERN_SUCCESS,
              let dictionary = properties?.takeRetainedValue() as? [String: Any]
        else { return [:] }
        return dictionary
    }
}
