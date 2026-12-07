import MenuStatsCore
import SwiftUI

struct MemoryPopup: View {
    let monitor: Monitor
    let interval: Double
    let openSettings: () -> Void

    var body: some View {
        PopupScaffold(metric: .memory, value: monitor.headerValue(for: .memory), openSettings: openSettings) {
            HistoryChart(series: [.init(name: "Used", values: monitor.memoryHistory.values, color: .purple)],
                         maxValue: 1, format: { Format.percent($0) }, interval: interval)
        } detail: {
            VStack(alignment: .leading, spacing: 8) {
                DetailRow(label: "App", value: size(monitor.memory.app))
                DetailRow(label: "Wired", value: size(monitor.memory.wired))
                DetailRow(label: "Compressed", value: size(monitor.memory.compressed))
                DetailRow(label: "Cached files", value: size(monitor.memory.cached))
                if let swap = monitor.swap {
                    DetailRow(label: "Swap used", value: "\(size(swap.used)) of \(size(swap.total))")
                }
                DetailRow(label: "Pressure") {
                    Text(pressure.label).foregroundStyle(pressure.color).fontWeight(.medium)
                }
            }
        }
    }

    private func size(_ bytes: UInt64) -> String { Format.memory(Double(bytes)) }

    private var pressure: (label: String, color: Color) {
        switch monitor.pressure {
        case .normal: ("Normal", .green)
        case .warning: ("Warning", .yellow)
        case .critical: ("Critical", .red)
        }
    }
}
