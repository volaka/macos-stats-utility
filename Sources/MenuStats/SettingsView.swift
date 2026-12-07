import MenuStatsCore
import SwiftUI

struct SettingsView: View {
    let settings: AppSettings

    private var version: String {
        Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? AppVersion.current
    }

    var body: some View {
        @Bindable var settings = settings
        VStack(alignment: .leading, spacing: 16) {
            VStack(alignment: .leading, spacing: 8) {
                Text("Menu bar items").font(.headline)
                ForEach(Metric.allCases.filter { settings.available.contains($0) }) { metric in
                    let isOn = settings.visible.contains(metric)
                    Toggle(isOn: Binding(
                        get: { isOn },
                        set: { settings.setEnabled($0, for: metric) }
                    )) {
                        Label {
                            Text(metric.title)
                        } icon: {
                            // SF Symbols differ in width; a fixed frame keeps the labels aligned.
                            Image(systemName: metric.symbol).frame(width: 20)
                        }
                    }
                    .disabled(isOn && !settings.canDisable(metric))
                }
            }
            VStack(alignment: .leading, spacing: 8) {
                Text("Update interval").font(.headline)
                Picker("Update interval", selection: $settings.interval) {
                    ForEach(AppSettings.allowedIntervals, id: \.self) { Text("\(Int($0)) s").tag($0) }
                }
                .pickerStyle(.segmented)
                .labelsHidden()
            }
            VStack(alignment: .leading, spacing: 8) {
                Text("History").font(.headline)
                Picker("History", selection: $settings.retention) {
                    ForEach(Array(zip(AppSettings.allowedRetentions, ["1 hour", "1 day", "7 days"])), id: \.0) {
                        Text($0.1).tag($0.0)
                    }
                }
                .pickerStyle(.segmented)
                .labelsHidden()
                Text("Graph history is kept on this Mac for this long.")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            }
            Divider()
            HStack {
                Text("MenuStats \(version)").foregroundStyle(.secondary)
                Spacer()
                Link("Documentation", destination: URL(string: "https://volaka.github.io/macos-stats-utility/")!)
            }
        }
        .padding(20)
        .frame(width: 320)
    }
}
