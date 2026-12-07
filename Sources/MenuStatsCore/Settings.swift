import Foundation
import Observation

@MainActor @Observable
public final class Settings {
    public static let allowedIntervals: [Double] = [1, 2, 5]
    private static let enabledKey = "enabledMetrics"
    private static let intervalKey = "updateInterval"
    private static let defaultInterval: Double = 2

    @ObservationIgnored private let defaults: UserDefaults

    public var available: Set<Metric>
    public private(set) var enabled: Set<Metric>
    public var interval: Double {
        didSet { defaults.set(interval, forKey: Self.intervalKey) }
    }

    public init(defaults: UserDefaults = .standard, available: Set<Metric> = Set(Metric.allCases)) {
        self.defaults = defaults
        self.available = available
        if let stored = defaults.array(forKey: Self.enabledKey) as? [String] {
            enabled = Set(stored.compactMap(Metric.init(rawValue:)))
        } else {
            enabled = Self.defaultMetrics
        }
        let storedInterval = defaults.object(forKey: Self.intervalKey) as? Double
        interval = storedInterval.flatMap { Self.allowedIntervals.contains($0) ? $0 : nil } ?? Self.defaultInterval
    }

    private static var defaultMetrics: Set<Metric> {
        Set(Metric.allCases.filter(\.defaultEnabled))
    }

    /// Enabled metrics that are actually available, in menu bar order.
    public var visible: [Metric] {
        let shown = Metric.allCases.filter { enabled.contains($0) && available.contains($0) }
        if !shown.isEmpty { return shown }
        return Metric.allCases.filter { Self.defaultMetrics.contains($0) && available.contains($0) }
    }

    public func canDisable(_ metric: Metric) -> Bool {
        let shown = enabled.intersection(available)
        guard shown.contains(metric) else { return true }
        return !shown.subtracting([metric]).isEmpty
    }

    public func setEnabled(_ isOn: Bool, for metric: Metric) {
        if isOn {
            enabled.insert(metric)
        } else {
            guard canDisable(metric) else { return }
            enabled.remove(metric)
        }
        defaults.set(enabled.map(\.rawValue).sorted(), forKey: Self.enabledKey)
    }
}
