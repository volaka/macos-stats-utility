import MenuStatsCore
import SwiftUI

struct GPUPopup: View {
    let monitor: Monitor
    let interval: Double
    let openSettings: () -> Void

    var body: some View {
        PopupScaffold(metric: .gpu, value: monitor.headerValue(for: .gpu), openSettings: openSettings) {
            if monitor.gpu?.stats == nil {
                Text("GPU statistics are not available on this Mac.")
                    .font(.callout)
                    .foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity, minHeight: 120)
            } else {
                HistoryChart(series: [.init(name: "GPU", values: monitor.gpuHistory.values, color: .orange)],
                             maxValue: 1, format: { Format.percent($0) }, interval: interval)
            }
        } detail: {
            VStack(alignment: .leading, spacing: 8) {
                if let gpu = monitor.gpu { DetailRow(label: "Name", value: gpu.name) }
                if let renderer = monitor.gpu?.stats?.renderer {
                    DetailRow(label: "Renderer", value: Format.percent(renderer))
                }
                if let tiler = monitor.gpu?.stats?.tiler {
                    DetailRow(label: "Tiler", value: Format.percent(tiler))
                }
            }
        }
    }
}
