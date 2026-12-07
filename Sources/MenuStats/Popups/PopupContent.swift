import MenuStatsCore
import SwiftUI

/// Popup body for a metric. Tasks 7-8 add per-metric details; for now only the chart.
@MainActor @ViewBuilder
func popup(for metric: Metric, monitor: Monitor, interval: Double, openSettings: @escaping () -> Void) -> some View {
    PopupContent(metric: metric, monitor: monitor, interval: interval, openSettings: openSettings)
}

private struct PopupContent: View {
    let metric: Metric
    let monitor: Monitor
    let interval: Double
    let openSettings: () -> Void

    var body: some View {
        PopupScaffold(metric: metric, value: value, openSettings: openSettings) {
            HistoryChart(series: series, maxValue: maxValue, format: format, interval: interval)
        } detail: {
            EmptyView()
        }
    }

    private var percentFormat: (Double) -> String { { Format.percent($0) } }

    private var format: (Double) -> String {
        switch metric {
        case .disk, .network: { Format.rate($0) }
        default: percentFormat
        }
    }

    private var maxValue: Double? {
        switch metric {
        case .disk, .network: nil
        default: 1
        }
    }

    private var value: String {
        switch metric {
        case .cpu: Format.labelPercent(monitor.cpu.total)
        case .gpu: Format.labelPercent(monitor.gpu?.stats?.utilization)
        case .memory: Format.memory(Double(monitor.memory.used))
        case .disk: "\(Format.rate(monitor.diskRead)) / \(Format.rate(monitor.diskWrite))"
        case .network: "\u{2191} \(Format.rate(monitor.upload))  \u{2193} \(Format.rate(monitor.download))"
        case .battery: Format.labelPercent(monitor.battery?.charge)
        }
    }

    private var series: [HistoryChart.Series] {
        switch metric {
        case .cpu: [.init(name: "CPU", values: monitor.cpuHistory.values, color: .blue)]
        case .gpu: [.init(name: "GPU", values: monitor.gpuHistory.values, color: .orange)]
        case .memory:
            [.init(name: "Used", values: monitor.memoryHistory.values, color: .purple)]
        case .disk:
            [.init(name: "Read", values: monitor.diskReadHistory.values, color: .teal),
             .init(name: "Write", values: monitor.diskWriteHistory.values, color: .pink)]
        case .network:
            [.init(name: "Upload", values: monitor.uploadHistory.values, color: .orange),
             .init(name: "Download", values: monitor.downloadHistory.values, color: .green)]
        case .battery: [.init(name: "Charge", values: monitor.batteryHistory.values, color: .green)]
        }
    }
}
