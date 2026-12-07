import AppKit
import MenuStatsCore
import Observation
import SwiftUI

@MainActor
final class StatusBarController: NSObject, NSPopoverDelegate {
    private let monitor: Monitor
    private let settings: AppSettings
    private let openSettings: () -> Void
    private var items: [Metric: NSStatusItem] = [:]
    private var popovers: [Metric: NSPopover] = [:]
    private var lastClose: [Metric: Date] = [:]

    /// A transient popover closes on mouse-down, just before the button action fires; a reopen
    /// that soon after its own close is that same click and must be ignored.
    static func shouldOpen(lastClose: Date?, now: Date) -> Bool {
        guard let lastClose else { return true }
        return now.timeIntervalSince(lastClose) > 0.25
    }

    init(monitor: Monitor, settings: AppSettings, openSettings: @escaping () -> Void) {
        self.monitor = monitor
        self.settings = settings
        self.openSettings = openSettings
        super.init()
        rebuild()
        observeVisible()
    }

    func closePopovers() {
        for popover in popovers.values where popover.isShown { popover.close() }
    }

    private func observeVisible() {
        withObservationTracking {
            _ = settings.visible
        } onChange: { [weak self] in
            Task { @MainActor in
                self?.rebuild()
                self?.observeVisible()
            }
        }
    }

    /// Recreates all items right-to-left so they keep `Metric.allCases` order left to right.
    private func rebuild() {
        let visible = settings.visible
        for metric in Array(items.keys) {
            popovers[metric]?.close()
            if let item = items.removeValue(forKey: metric) { NSStatusBar.system.removeStatusItem(item) }
        }
        for metric in visible.reversed() { items[metric] = makeItem(for: metric) }
    }

    private func makeItem(for metric: Metric) -> NSStatusItem {
        let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        let hosting = PassthroughHostingView(rootView: MenuBarLabel(metric: metric, monitor: monitor))
        item.length = hosting.fittingSize.width
        if let button = item.button {
            hosting.translatesAutoresizingMaskIntoConstraints = false
            button.addSubview(hosting)
            NSLayoutConstraint.activate([
                hosting.leadingAnchor.constraint(equalTo: button.leadingAnchor),
                hosting.trailingAnchor.constraint(equalTo: button.trailingAnchor),
                hosting.topAnchor.constraint(equalTo: button.topAnchor),
                hosting.bottomAnchor.constraint(equalTo: button.bottomAnchor)
            ])
            button.target = self
            button.action = #selector(toggle(_:))
            button.setAccessibilityLabel(metric.title)
            button.identifier = NSUserInterfaceItemIdentifier(metric.rawValue)
        }
        return item
    }

    private func metric(for button: NSStatusBarButton) -> Metric? {
        button.identifier.flatMap { Metric(rawValue: $0.rawValue) }
    }

    @objc private func toggle(_ sender: NSStatusBarButton) {
        guard let metric = metric(for: sender) else { return }
        if let popover = popovers[metric], popover.isShown {
            popover.close()
            return
        }
        guard Self.shouldOpen(lastClose: lastClose[metric], now: Date()) else { return }
        for other in popovers.values where other.isShown { other.close() }
        let popover = NSPopover()
        popover.behavior = .transient
        popover.delegate = self
        popover.contentViewController = NSHostingController(
            rootView: popup(for: metric, monitor: monitor, interval: settings.interval, openSettings: openSettings)
        )
        popovers[metric] = popover
        popover.show(relativeTo: sender.bounds, of: sender, preferredEdge: .minY)
        NSApp.activate()
        updateDetail()
    }

    func popoverDidClose(_ notification: Notification) {
        if let closed = notification.object as? NSPopover,
           let metric = popovers.first(where: { $0.value === closed })?.key {
            popovers[metric] = nil
            lastClose[metric] = Date()
        }
        updateDetail()
    }

    private func updateDetail() {
        monitor.detailMetrics = Set(popovers.filter { $0.value.isShown }.keys)
    }
}
