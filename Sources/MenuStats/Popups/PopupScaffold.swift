import AppKit
import MenuStatsCore
import SwiftUI

/// Shared popup layout: header, chart, per-metric detail, footer.
struct PopupScaffold<Detail: View>: View {
    let metric: Metric
    let value: String
    let openSettings: () -> Void
    let chart: AnyView
    let detail: Detail

    init(
        metric: Metric,
        value: String,
        openSettings: @escaping () -> Void,
        @ViewBuilder chart: () -> some View,
        @ViewBuilder detail: () -> Detail
    ) {
        self.metric = metric
        self.value = value
        self.openSettings = openSettings
        self.chart = AnyView(chart())
        self.detail = detail()
    }

    var body: some View {
        GlassEffectContainer(spacing: 10) {
            VStack(alignment: .leading, spacing: 10) {
                header
                chart
                detail
                Divider()
                footer
            }
            .padding(14)
        }
        .frame(width: 320)
    }

    private var header: some View {
        HStack(alignment: .firstTextBaseline) {
            Label(metric.title, systemImage: metric.symbol)
                .font(.headline)
            Spacer()
            Text(value)
                .font(.system(.title2, design: .monospaced).weight(.medium))
                .lineLimit(1)
                .minimumScaleFactor(0.6)
        }
    }

    private var footer: some View {
        HStack {
            Button(action: openSettings) {
                Label("Settings\u{2026}", systemImage: "gearshape")
            }
            .buttonStyle(FooterButtonStyle())
            Spacer()
            Button("Quit") { NSApplication.shared.terminate(nil) }
                .keyboardShortcut("q")
                .buttonStyle(FooterButtonStyle())
        }
    }
}

/// Explicit colours so the footer buttons never take the dimmed look of an inactive window.
struct FooterButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.body)
            .foregroundStyle(Color.primary)
            .padding(.horizontal, 12)
            .padding(.vertical, 5)
            .background(
                Capsule().fill(Color.primary.opacity(configuration.isPressed ? 0.22 : 0.10))
            )
            .overlay(Capsule().strokeBorder(Color.primary.opacity(0.12), lineWidth: 0.5))
            .contentShape(Capsule())
    }
}
