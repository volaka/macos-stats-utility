import MenuStatsCore
import SwiftUI

struct NetworkPopup: View {
    let monitor: Monitor
    let interval: Double
    let openSettings: () -> Void

    var body: some View {
        PopupScaffold(metric: .network, value: monitor.headerValue(for: .network), openSettings: openSettings) {
            HistoryChart(
                series: [.init(name: "Download", values: monitor.downloadHistory.values, color: .green),
                         .init(name: "Upload", values: monitor.uploadHistory.values, color: .orange)],
                maxValue: nil, format: { Format.rate($0) }, interval: interval)
        } detail: {
            VStack(alignment: .leading, spacing: 8) {
                DetailRow(label: "Download", value: Format.rate(monitor.download))
                DetailRow(label: "Upload", value: Format.rate(monitor.upload))
                Divider()
                DetailRow(label: "Interface", value: interface)
                DetailRow(label: "Local IP", value: monitor.networkDetails?.ipv4 ?? "\u{2014}")
                DetailRow(label: "Received", value: Format.bytes(Double(monitor.totalReceived)))
                DetailRow(label: "Sent", value: Format.bytes(Double(monitor.totalSent)))
            }
        }
    }

    private var interface: String {
        monitor.networkDetails.map { "\($0.displayName) (\($0.bsdName))" } ?? "\u{2014}"
    }
}
