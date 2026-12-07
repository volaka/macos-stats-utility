import AppKit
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
    private var observers: [any NSObjectProtocol] = []

    func applicationDidFinishLaunching(_ notification: Notification) {
        var available = Set(Metric.allCases)
        if Stats.battery(from: Stats.readBatteryProperties()) == nil { available.remove(.battery) }
        let settings = AppSettings(available: available)
        let monitor = Monitor(settings: settings)
        monitor.start()
        self.settings = settings
        self.monitor = monitor
        // Task 9 replaces this placeholder with the settings window.
        controller = StatusBarController(monitor: monitor, settings: settings, openSettings: {})

        let center = NSWorkspace.shared.notificationCenter
        for name in [NSWorkspace.didMountNotification, NSWorkspace.didUnmountNotification] {
            observers.append(center.addObserver(forName: name, object: nil, queue: .main) { _ in
                MainActor.assumeIsolated { monitor.refreshVolumes() }
            })
        }
    }
}
