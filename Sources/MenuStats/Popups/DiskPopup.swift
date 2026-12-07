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
                VolumeList(volumes: monitor.volumes)
            }
        }
    }
}

/// Volume rows, scrolling once they exceed `maxHeight` so the popover never outgrows the screen.
private struct VolumeList: View {
    static let maxHeight: CGFloat = 190
    let volumes: [Volume]
    @State private var contentHeight: CGFloat = 0

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 8) {
                ForEach(volumes) { VolumeRow(volume: $0) }
            }
            .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { contentHeight = $0 }
        }
        .scrollBounceBehavior(.basedOnSize)
        .frame(height: min(contentHeight, Self.maxHeight))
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
