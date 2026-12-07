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
                // Always present so the popup height does not change when the first detail sample lands.
                DetailRow(label: "Swap used", value: swapText)
                DetailRow(label: "Pressure") {
                    Text(pressure.label).foregroundStyle(pressure.color).fontWeight(.medium)
                }
            }
        }
    }

    private var swapText: String {
        monitor.swap.map { "\(size($0.used)) of \(size($0.total))" } ?? "\u{2014}"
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
