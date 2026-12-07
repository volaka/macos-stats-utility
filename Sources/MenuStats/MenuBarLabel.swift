import AppKit
import MenuStatsCore
import SwiftUI

/// Icon plus value for one status item. Hidden placeholder text reserves the widest expected
/// string, so the item never changes width as values change.
struct MenuBarLabel: View {
    let metric: Metric
    let monitor: Monitor

    var body: some View {
        HStack(spacing: 3) {
            Image(systemName: symbol)
            if metric == .network {
                VStack(alignment: .leading, spacing: 0) {
                    reserved("\u{2191} \(Format.rate(upload))", widest: "\u{2191} 999.9 MB/s")
                    reserved("\u{2193} \(Format.rate(download))", widest: "\u{2193} 999.9 MB/s")
                }
                .font(.system(size: 9).monospacedDigit())
            } else {
                reserved(value, widest: "100%")
                    .font(.system(size: 13).monospacedDigit())
            }
        }
        .foregroundStyle(.primary)
        .padding(.horizontal, 4)
        .fixedSize()
    }

    private func reserved(_ text: String, widest: String) -> some View {
        Text(widest)
            .hidden()
            .overlay(alignment: .trailing) { Text(text) }
    }

    private var upload: Double { monitor.upload }
    private var download: Double { monitor.download }

    private var symbol: String {
        metric == .battery ? monitor.battery?.symbol ?? metric.symbol : metric.symbol
    }

    private var memoryFraction: Double? {
        monitor.memoryTotal == 0 ? nil : Double(monitor.memory.used) / Double(monitor.memoryTotal)
    }

    private var value: String {
        switch metric {
        case .cpu: Format.labelPercent(monitor.cpu.total)
        case .gpu: Format.labelPercent(monitor.gpu?.stats?.utilization)
        case .memory:
            Format.labelPercent(memoryFraction)
        case .disk: Format.labelPercent(monitor.startupVolume?.fraction)
        case .network: ""
        case .battery: Format.labelPercent(monitor.battery?.charge)
        }
    }
}

/// Hosting view that lets clicks fall through to the status item's button.
final class PassthroughHostingView<Content: View>: NSHostingView<Content> {
    override func hitTest(_ point: NSPoint) -> NSView? { nil }
}
