import MenuStatsCore

/// The one place that maps a metric to the strings shown for it.
extension Monitor {
    var memoryFraction: Double? {
        memoryTotal == 0 ? nil : Double(memory.used) / Double(memoryTotal)
    }

    /// Short value for the menu bar (whole percent or an em dash). Network shows rates instead.
    func labelValue(for metric: Metric) -> String {
        switch metric {
        case .cpu: Format.labelPercent(cpu.total)
        case .gpu: Format.labelPercent(gpu?.stats?.utilization)
        case .memory: Format.labelPercent(memoryFraction)
        case .disk: Format.labelPercent(startupVolume?.fraction)
        case .network: ""
        case .battery: Format.labelPercent(battery?.charge)
        }
    }

    /// Big value in a popup header.
    func headerValue(for metric: Metric) -> String {
        switch metric {
        case .memory: "\(Format.memory(Double(memory.used))) / \(Format.memory(Double(memoryTotal)))"
        case .network: "\u{2191} \(Format.rate(upload))  \u{2193} \(Format.rate(download))"
        default: labelValue(for: metric)
        }
    }
}
