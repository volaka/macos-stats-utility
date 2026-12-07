import AppKit
import MenuStatsCore
import Observation
import SwiftUI

/// Hosting view that handles the click that also activates the window.
private final class FirstMouseHostingView<Content: View>: NSHostingView<Content> {
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
}

private final class FirstMouseHostingController<Content: View>: NSHostingController<Content> {
    override func loadView() { view = FirstMouseHostingView(rootView: rootView) }
}

@MainActor
final class StatusBarController: NSObject, NSPopoverDelegate {
    private let monitor: Monitor
    private let settings: AppSettings
    private let openSettings: () -> Void
    private var items: [Metric: NSStatusItem] = [:]
    private var popovers: [Metric: NSPopover] = [:]
    private var lastClose: [Metric: Date] = [:]
    private var shown: [Metric: MenuBarContent] = [:]
    private var generations: [Metric: Int] = [:]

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
        if let button = item.button {
            button.imagePosition = .imageOnly
            button.target = self
            button.action = #selector(toggle(_:))
            button.setAccessibilityLabel(metric.title)
            button.identifier = NSUserInterfaceItemIdentifier(metric.rawValue)
        }
        shown[metric] = nil
        let generation = (generations[metric] ?? 0) + 1
        generations[metric] = generation
        track(metric, item: item, generation: generation)
        return item
    }

    /// Re-renders the item whenever a value it shows changes; unchanged content is skipped.
    private func track(_ metric: Metric, item: NSStatusItem, generation: Int) {
        let content = withObservationTracking {
            monitor.menuBarContent(for: metric)
        } onChange: { [weak self] in
            Task { @MainActor in
                guard let self, self.generations[metric] == generation, let current = self.items[metric] else { return }
                self.track(metric, item: current, generation: generation)
            }
        }
        guard shown[metric] != content else { return }
        shown[metric] = content
        let scale = item.button?.window?.backingScaleFactor ?? 2
        guard let image = MenuBarLabel.image(metric: metric, content: content, scale: scale) else { return }
        item.button?.image = image
        // Keep the item width fixed while its popover is open so the anchor cannot move.
        if popovers[metric]?.isShown != true, item.length != image.size.width { item.length = image.size.width }
    }

    private func metric(for button: NSStatusBarButton) -> Metric? {
        button.identifier.flatMap { Metric(rawValue: $0.rawValue) }
    }

    func open(_ metric: Metric) {
        if let button = items[metric]?.button { toggle(button) }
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
        let hosting = FirstMouseHostingController(
            // Top-aligned, so any overflow clips the bottom and never hides the header.
            rootView: AnyView(content(for: metric).frame(maxHeight: .infinity, alignment: .top))
        )
        // A fixed content size: letting the hosting controller resize the popover after it is
        // shown moved its window away from the status item.
        hosting.sizingOptions = []
        popover.contentViewController = hosting
        popover.animates = false
        popovers[metric] = popover
        // Sized from the cached volumes; a changed list arrives later and `trackVolumes` re-fits.
        if metric == .disk { monitor.refreshVolumes() }
        popover.contentSize = fittingSize(for: metric, anchor: sender)
        NSApp.activate()
        popover.show(relativeTo: sender.bounds, of: sender, preferredEdge: .minY)
        popover.contentViewController?.view.window?.makeKey()
        if metric == .disk { trackVolumes(popover: popover, anchor: sender) }
        updateDetail()
    }

    private func content(for metric: Metric) -> AnyView {
        AnyView(popup(for: metric, monitor: monitor, interval: settings.interval, openSettings: openSettings))
    }

    /// Content size at the fixed popover width, capped so the popover stays on the item's screen.
    private func fittingSize(for metric: Metric, anchor: NSView) -> CGSize {
        // Measured on the unwrapped content: the top-aligning frame would take all the height offered.
        let measuring = NSHostingController(rootView: content(for: metric))
        var size = measuring.sizeThatFits(in: CGSize(width: 320, height: 10_000))
        if let window = anchor.window, let screen = window.screen {
            // Room between the menu bar item and the bottom of the visible area, minus the arrow.
            let room = window.frame.minY - screen.visibleFrame.minY - 24
            size.height = min(size.height, max(room, 200))
        }
        return size
    }

    /// Re-fits the Disk popover when volumes come or go while it is open. The window's top edge
    /// is pinned, so only the bottom moves.
    private func trackVolumes(popover: NSPopover, anchor: NSView) {
        withObservationTracking {
            _ = monitor.volumes.map(\.id)
        } onChange: { [weak self, weak popover, weak anchor] in
            Task { @MainActor in
                guard let self, let popover, popover.isShown, let anchor,
                      popover.contentViewController != nil else { return }
                // Let SwiftUI lay out the new rows before measuring.
                try? await Task.sleep(for: .milliseconds(50))
                let window = popover.contentViewController?.view.window
                let top = window?.frame.maxY
                popover.contentSize = self.fittingSize(for: .disk, anchor: anchor)
                if let window, let top, window.frame.maxY != top {
                    window.setFrameOrigin(NSPoint(x: window.frame.minX, y: top - window.frame.height))
                }
                self.trackVolumes(popover: popover, anchor: anchor)
            }
        }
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
