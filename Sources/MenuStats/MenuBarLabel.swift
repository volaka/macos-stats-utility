import AppKit
import MenuStatsCore
import SwiftUI

/// What one status item currently shows. Equatable so an unchanged label is never re-rendered.
struct MenuBarContent: Equatable {
    let symbol: String
    /// One value, or the upload and download rates for the network item.
    let lines: [String]
}

/// Icon plus value for one status item. Hidden placeholder text reserves the widest expected
/// string, so the item never changes width as values change.
struct MenuBarLabel: View {
    let metric: Metric
    let content: MenuBarContent

    var body: some View {
        HStack(spacing: 3) {
            Image(systemName: content.symbol)
            if metric == .network {
                VStack(alignment: .leading, spacing: 0) {
                    reserved(content.lines[0], widest: "\u{2191} 999.9 MB/s")
                    reserved(content.lines[1], widest: "\u{2193} 999.9 MB/s")
                }
                .font(.system(size: 9).monospacedDigit())
            } else {
                reserved(content.lines[0], widest: "100%")
                    .font(.system(size: 13).monospacedDigit())
            }
        }
        // Regular-weight glyphs are mostly antialiased edges once tinted, and read as grey beside
        // the system's heavier menu bar items.
        .fontWeight(.medium)
        .foregroundStyle(.black)
        .padding(.horizontal, 4)
        .fixedSize()
    }

    private func reserved(_ text: String, widest: String) -> some View {
        Text(widest)
            .hidden()
            .overlay(alignment: .trailing) { Text(text) }
    }

    /// Renders the label to a template image, which the menu bar tints for light, dark and
    /// highlighted states. A live hosting view in the status button made AppKit re-layout and
    /// re-snapshot the SwiftUI tree on every refresh (about 3% idle CPU).
    @MainActor
    static func image(metric: Metric, content: MenuBarContent, scale: CGFloat) -> NSImage? {
        let renderer = ImageRenderer(content: MenuBarLabel(metric: metric, content: content))
        renderer.scale = scale
        guard let image = renderer.nsImage else { return nil }
        image.isTemplate = true
        return image
    }
}

extension Monitor {
    func menuBarContent(for metric: Metric) -> MenuBarContent {
        let symbol = metric == .battery ? battery?.symbol ?? metric.symbol : metric.symbol
        if metric == .network {
            return MenuBarContent(symbol: symbol, lines: [
                "\u{2191} \(Format.rate(upload))", "\u{2193} \(Format.rate(download))"
            ])
        }
        return MenuBarContent(symbol: symbol, lines: [labelValue(for: metric)])
    }
}
