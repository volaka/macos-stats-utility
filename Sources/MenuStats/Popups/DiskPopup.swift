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
    static let rowHeight: CGFloat = 38
    static let spacing: CGFloat = 8

    /// Exact list height from the row count, so the open-time fit needs no measuring pass.
    private var height: CGFloat {
        let count = CGFloat(volumes.count)
        return min(count * Self.rowHeight + max(count - 1, 0) * Self.spacing, Self.maxHeight)
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: Self.spacing) {
                ForEach(volumes) { VolumeRow(volume: $0).frame(height: Self.rowHeight) }
            }
        }
        .scrollBounceBehavior(.basedOnSize)
        .frame(height: height)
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
