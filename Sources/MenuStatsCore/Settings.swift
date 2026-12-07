import Foundation
import Observation

@MainActor @Observable
public final class Settings {
    public static let allowedIntervals: [Double] = [1, 2, 5]
    public static let allowedRetentions: [Double] = [3600, 86400, 604800]
    private static let retentionKey = "historyRetention"
    private static let defaultRetention: Double = 86400
    private static let enabledKey = "enabledMetrics"
    private static let intervalKey = "updateInterval"
    private static let defaultInterval: Double = 2

    @ObservationIgnored private let defaults: UserDefaults

    public var available: Set<Metric>
    public private(set) var enabled: Set<Metric>
    public var interval: Double {
        didSet {
            if !Self.allowedIntervals.contains(interval) { interval = Self.defaultInterval }
            defaults.set(interval, forKey: Self.intervalKey)
        }
    }

    /// How long persisted history is kept, in seconds.
    public var retention: Double {
        didSet {
            if !Self.allowedRetentions.contains(retention) { retention = Self.defaultRetention }
            defaults.set(retention, forKey: Self.retentionKey)
        }
    }

    public init(defaults: UserDefaults = .standard, available: Set<Metric> = Set(Metric.allCases)) {
        self.defaults = defaults
        self.available = available
        var stored = Self.defaultMetrics
        if let raw = defaults.array(forKey: Self.enabledKey) as? [String] {
            stored = Set(raw.compactMap(Metric.init(rawValue:)))
        }
        // A stored set with nothing shown would make `visible` fall back while `enabled` disagrees.
        enabled = stored.isDisjoint(with: available) ? Self.defaultMetrics : stored
        let storedInterval = defaults.object(forKey: Self.intervalKey) as? Double
        interval = storedInterval.flatMap { Self.allowedIntervals.contains($0) ? $0 : nil } ?? Self.defaultInterval
        let storedRetention = defaults.object(forKey: Self.retentionKey) as? Double
        retention = storedRetention.flatMap { Self.allowedRetentions.contains($0) ? $0 : nil }
            ?? Self.defaultRetention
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
