import AppKit
import SwiftUI
import MenuStatsCore

typealias AppSettings = MenuStatsCore.Settings

@main
enum Main {
    @MainActor
    static func main() {
        if CommandLine.arguments.dropFirst().contains("--version") {
            let info = Bundle.main.infoDictionary
            let version = info?["CFBundleShortVersionString"] as? String ?? AppVersion.current
            print("MenuStats \(version)")
            exit(0)
        }
        let app = NSApplication.shared
        let delegate = AppDelegate()
        app.delegate = delegate
        app.setActivationPolicy(.accessory)
        app.run()
    }
}

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    private var settings: AppSettings?
    private var monitor: Monitor?
    private var controller: StatusBarController?
    private var settingsWindow: NSWindow?
    private var observers: [any NSObjectProtocol] = []

    func applicationDidFinishLaunching(_ notification: Notification) {
        var available = Set(Metric.allCases)
        if Stats.battery(from: Stats.readBatteryProperties()) == nil { available.remove(.battery) }
        let settings = AppSettings(available: available)
        let monitor = Monitor(settings: settings)
        monitor.start()
        self.settings = settings
        self.monitor = monitor
        controller = StatusBarController(
            monitor: monitor, settings: settings, openSettings: { [weak self] in self?.openSettings() }
        )
        if CommandLine.arguments.dropFirst().contains("--settings") { openSettings() }
        // Debug aid for measuring popover placement: `--open cpu` opens that popup after launch.
        #if DEBUG
        let args = CommandLine.arguments
        if let flag = args.firstIndex(of: "--open"), args.indices.contains(flag + 1),
           let metric = Metric(rawValue: args[flag + 1]) {
            Task { @MainActor [weak self] in
                try? await Task.sleep(for: .seconds(1))
                self?.controller?.open(metric)
            }
        }
        #endif

        let center = NSWorkspace.shared.notificationCenter
        for name in [NSWorkspace.didMountNotification, NSWorkspace.didUnmountNotification] {
            observers.append(center.addObserver(forName: name, object: nil, queue: .main) { _ in
                MainActor.assumeIsolated { monitor.refreshVolumes() }
            })
        }
    }

    func openSettings() {
        guard let settings else { return }
        controller?.closePopovers()
        let window = settingsWindow ?? makeSettingsWindow(settings: settings)
        if settingsWindow == nil {
            settingsWindow = window
            window.center()
        }
        NSApp.activate()
        window.makeKeyAndOrderFront(nil)
    }

    private func makeSettingsWindow(settings: AppSettings) -> NSWindow {
        let window = NSWindow(
            contentViewController: NSHostingController(rootView: SettingsView(settings: settings))
        )
        window.styleMask = [.titled, .closable]
        window.title = "MenuStats Settings"
        window.isReleasedWhenClosed = false
        return window
    }
}
