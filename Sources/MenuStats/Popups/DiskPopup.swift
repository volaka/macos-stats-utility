import MenuStatsCore
import SwiftUI

struct DiskPopup: View {
    let monitor: Monitor
    let interval: Double
    let openSettings: () -> Void

    var body: some View {
        PopupScaffold(metric: .disk, value: monitor.headerValue(for: .disk), openSettings: openSettings) {
            HistoryChart(
                series: [.init(name: "Read", values: monitor.diskReadHistory.values, color: .blue),
                         .init(name: "Write", values: monitor.diskWriteHistory.values, color: .orange)],
                maxValue: nil, format: { Format.rate($0) }, interval: interval)
        } detail: {
            VStack(alignment: .leading, spacing: 8) {
                DetailRow(label: "Read", value: Format.rate(monitor.diskRead))
                DetailRow(label: "Write", value: Format.rate(monitor.diskWrite))
                Divider()
                ForEach(monitor.volumes) { volume in
                    VolumeRow(volume: volume)
                        .transition(.opacity.combined(with: .move(edge: .top)))
                }
            }
            .animation(.default, value: monitor.volumes.map(\.id))
        }
    }
}

private struct VolumeRow: View {
    let volume: Volume

    var body: some View {
        VStack(alignment: .leading, spacing: 3) {
            HStack {
                Image(systemName: volume.isInternal ? "internaldrive" : "externaldrive")
                    .foregroundStyle(.secondary)
                Text(volume.name).lineLimit(1)
                Spacer()
                Text("\(Format.bytes(Double(volume.used))) of \(Format.bytes(Double(volume.total)))")
                    .font(.caption.monospacedDigit())
                    .foregroundStyle(.secondary)
            }
            .font(.callout)
            CapacityBar(fraction: volume.fraction)
        }
    }
}
