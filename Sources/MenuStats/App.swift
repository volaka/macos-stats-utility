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
        // Before anything creates a menu bar item or opens the history. The lock lasts until exit.
        if InstanceLock.acquire(at: InstanceLock.defaultURL) == .heldElsewhere {
            FileHandle.standardError.write(Data("MenuStats is already running.\n".utf8))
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
    private var terminateSignal: (any DispatchSourceSignal)?
    private var quitTimeout: Timer?
    private var hasRepliedToQuit = false

    func applicationDidFinishLaunching(_ notification: Notification) {
        var available = Set(Metric.allCases)
        if Stats.battery(from: Stats.readBatteryProperties()) == nil { available.remove(.battery) }
        let settings = AppSettings(available: available)
        let monitor = Monitor(settings: settings, store: HistoryStore(url: HistoryStore.defaultURL))
        monitor.start()
        handleTerminateSignal()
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

    /// Quit waits for the buffered history to reach the disk, but never longer than 3 s: more than
    /// SQLite's 2 s busy timeout, so a write that waits out a lock can still finish first.
    func applicationShouldTerminate(_ sender: NSApplication) -> NSApplication.TerminateReply {
        guard let monitor else { return .terminateNow }
        guard quitTimeout == nil else { return .terminateLater }
        // A run loop timer fires even when the main queue cannot drain.
        let timeout = Timer(timeInterval: 3, repeats: false) { [weak self] _ in
            MainActor.assumeIsolated { self?.replyToQuit() }
        }
        RunLoop.main.add(timeout, forMode: .common)
        quitTimeout = timeout
        Task {
            await monitor.flushHistory()
            replyToQuit()
        }
        return .terminateLater
    }

    private func replyToQuit() {
        guard !hasRepliedToQuit else { return }
        hasRepliedToQuit = true
        quitTimeout?.invalidate()
        NSApp.reply(toApplicationShouldTerminate: true)
    }

    /// `kill` and `brew services stop` send SIGTERM, which skips AppKit termination by default.
    private func handleTerminateSignal() {
        signal(SIGTERM, SIG_IGN)
        let source = DispatchSource.makeSignalSource(signal: SIGTERM, queue: .main)
        source.setEventHandler {
            // `terminate` spins a nested run loop while it waits for the reply. Calling it from this
            // main-queue block would keep the queue, and so the flush, from running.
            RunLoop.main.perform(inModes: [.common]) {
                MainActor.assumeIsolated { NSApp.terminate(nil) }
            }
        }
        source.resume()
        terminateSignal = source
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
