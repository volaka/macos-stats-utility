import Foundation
import IOKit

public struct Battery: Equatable, Sendable {
    public var charge: Double
    public var isCharging: Bool
    public var isPluggedIn: Bool
    public var health: Double?
    public var cycles: Int?
    public var temperature: Double?

    public init(
        charge: Double, isCharging: Bool, isPluggedIn: Bool, health: Double?, cycles: Int?, temperature: Double?
    ) {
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
    /// Only the charge level is required. Newer macOS keeps some keys inside `BatteryData`.
    /// Health uses the raw capacities because `MaxCapacity` is always 100 on Apple Silicon.
    public static func battery(from properties: [String: Any]) -> Battery? {
        let nested = properties["BatteryData"] as? [String: Any]
        func value<T>(_ key: String) -> T? { properties[key] as? T ?? nested?[key] as? T }

        // Both capacities from one dictionary: the two may use different units (percent or mAh).
        func level(_ source: [String: Any]?) -> Double? {
            guard let current = source?["CurrentCapacity"] as? Int,
                  let maximum = source?["MaxCapacity"] as? Int, maximum > 0
            else { return nil }
            return min(max(Double(current) / Double(maximum), 0), 1)
        }
        guard let charge = level(properties) ?? level(nested) else { return nil }

        var health: Double?
        if let rawMax: Int = value("AppleRawMaxCapacity"), let design: Int = value("DesignCapacity"), design > 0 {
            health = Double(rawMax) / Double(design)
        }
        let centidegrees: Int? = value("Temperature")

        return Battery(
            charge: charge,
            isCharging: value("IsCharging") ?? false,
            isPluggedIn: value("ExternalConnected") ?? false,
            health: health,
            cycles: value("CycleCount"),
            temperature: centidegrees.map { Double($0) / 100 }
        )
    }

    /// macOS 27 publishes the temperature only on the battery's `AppleSmartBatteryPack` child.
    static func addingBatteryPack(_ pack: [String: Any], to properties: [String: Any]) -> [String: Any] {
        let own = properties["BatteryData"] as? [String: Any] ?? [:]
        var merged = properties
        merged["BatteryData"] = own.merging(pack) { kept, _ in kept }
        return merged
    }

    public static func readBatteryProperties() -> [String: Any] {
        let battery = registryProperties(ofClass: "AppleSmartBattery")
        guard !battery.isEmpty else { return [:] }
        let pack = registryProperties(ofClass: "AppleSmartBatteryPack")["BatteryData"] as? [String: Any]
        return addingBatteryPack(pack ?? [:], to: battery)
    }

    private static func registryProperties(ofClass name: String) -> [String: Any] {
        let service = IOServiceGetMatchingService(kIOMainPortDefault, IOServiceMatching(name))
        guard service != 0 else { return [:] }
        defer { IOObjectRelease(service) }

        var properties: Unmanaged<CFMutableDictionary>?
        guard IORegistryEntryCreateCFProperties(service, &properties, kCFAllocatorDefault, 0) == KERN_SUCCESS,
              let dictionary = properties?.takeRetainedValue() as? [String: Any]
        else { return [:] }
        return dictionary
    }
}
