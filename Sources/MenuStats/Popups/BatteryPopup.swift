import MenuStatsCore
import SwiftUI

struct BatteryPopup: View {
    let monitor: Monitor
    let interval: Double
    let openSettings: () -> Void

    var body: some View {
        PopupScaffold(metric: .battery, value: monitor.headerValue(for: .battery), openSettings: openSettings) {
            HistoryChart(series: [.init(name: "Charge", values: monitor.batteryHistory.values, color: .green)],
                         maxValue: 1, format: { Format.percent($0) }, interval: interval)
        } detail: {
            VStack(alignment: .leading, spacing: 8) {
                if let battery = monitor.battery {
                    DetailRow(label: "Charge", value: Format.percent(battery.charge))
                    DetailRow(label: "State", value: state(battery))
                    DetailRow(label: "Health", value: Format.labelPercent(battery.health))
                    DetailRow(label: "Cycles", value: battery.cycles.map(String.init) ?? "\u{2014}")
                    DetailRow(label: "Temperature", value: Format.temperature(battery.temperature))
                } else {
                    Text("No battery found.").font(.callout).foregroundStyle(.secondary)
                }
            }
        }
    }

    private func state(_ battery: Battery) -> String {
        if battery.isCharging { return "Charging" }
        return battery.isPluggedIn ? "Plugged in" : "On battery"
    }
}
