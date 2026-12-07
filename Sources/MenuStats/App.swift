import Charts
import Foundation
import MenuStatsCore
import Observation
import SwiftUI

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
        MenuStatsApp.main()
    }
}

struct MenuStatsApp: App {
    @State private var monitor = Monitor()

    var body: some Scene {
        MenuBarExtra("MenuStats", systemImage: "gauge.with.dots.needle.50percent") {
            StatsPanel(monitor: monitor)
        }
        .menuBarExtraStyle(.window)
    }
}

struct StatsPanel: View {
    let monitor: Monitor

    var body: some View {
        GlassEffectContainer(spacing: 10) {
            VStack(spacing: 10) {
                Card(title: "CPU", symbol: "cpu", value: Format.percent(monitor.cpu)) {
                    Sparkline(values: monitor.cpuHistory.values, maxValue: 1, color: .blue)
                }

                Card(title: "Memory", symbol: "memorychip", value: memoryValue) {
                    ProgressView(value: Double(monitor.memoryUsed), total: Double(monitor.memoryTotal))
                        .tint(.purple)
                }

                Card(title: "Network", symbol: "network",
                     value: "↓ \(Format.rate(monitor.download))  ↑ \(Format.rate(monitor.upload))") {
                    let peak = max((monitor.downloadHistory.values + monitor.uploadHistory.values).max() ?? 1, 1)
                    ZStack {
                        Sparkline(values: monitor.downloadHistory.values, maxValue: peak, color: .green)
                        Sparkline(values: monitor.uploadHistory.values, maxValue: peak, color: .orange)
                    }
                }

                if let battery = monitor.battery {
                    Card(title: "Battery", symbol: battery.symbol,
                         value: "\(Format.percent(battery.charge)) · \(batteryState(battery))") {
                        HStack {
                            Text("Health \(Format.percent(battery.health))")
                            Spacer()
                            Text("Cycles \(battery.cycles)")
                            Spacer()
                            Text(String(format: "%.1f °C", battery.temperature))
                        }
                        .font(.caption)
                        .foregroundStyle(.secondary)
                    }
                }

                HStack {
                    Spacer()
                    Button("Quit") { NSApplication.shared.terminate(nil) }
                        .keyboardShortcut("q")
                        .buttonStyle(.glass)
                }
            }
        }
        .padding(12)
        .frame(width: 320)
    }

    private var memoryValue: String {
        "\(Format.memory(Double(monitor.memoryUsed))) / \(Format.memory(Double(monitor.memoryTotal)))"
    }

    private func batteryState(_ battery: Battery) -> String {
        if battery.isCharging { return "Charging" }
        return battery.isPluggedIn ? "Plugged in" : "On battery"
    }
}

struct Card<Content: View>: View {
    let title: String
    let symbol: String
    let value: String
    @ViewBuilder let content: Content

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Label(title, systemImage: symbol)
                    .font(.headline)
                Spacer()
                Text(value)
                    .font(.callout.monospacedDigit())
                    .foregroundStyle(.secondary)
            }
            content
        }
        .padding(12)
        .glassEffect(.regular, in: .rect(cornerRadius: 14))
    }
}

/// History graph; the y-axis scales to the data unless `maxValue` is given.
struct Sparkline: View {
    let values: [Double]
    var maxValue: Double?
    let color: Color

    var body: some View {
        Chart(Array(values.enumerated()), id: \.offset) { point in
            AreaMark(x: .value("Sample", point.offset), y: .value("Value", point.element))
                .foregroundStyle(color.opacity(0.25).gradient)
            LineMark(x: .value("Sample", point.offset), y: .value("Value", point.element))
                .foregroundStyle(color)
        }
        .chartXScale(domain: 0...(Monitor.historyLength - 1))
        .chartYScale(domain: 0...(maxValue ?? max(values.max() ?? 1, 1)))
        .chartXAxis(.hidden)
        .chartYAxis(.hidden)
        .frame(height: 36)
    }
}

@MainActor @Observable
final class Monitor {
    static let interval = 5.0
    static let historyLength = 60

    private(set) var cpu = 0.0
    private(set) var cpuHistory = History(limit: historyLength)
    private(set) var memoryUsed: UInt64 = 0
    let memoryTotal = ProcessInfo.processInfo.physicalMemory
    private(set) var download = 0.0
    private(set) var upload = 0.0
    private(set) var downloadHistory = History(limit: historyLength)
    private(set) var uploadHistory = History(limit: historyLength)
    private(set) var battery: Battery?

    private var lastTicks: CPUTicks?
    private var lastNet: NetBytes?
    private var lastSample = ContinuousClock.now

    // Samples for the app's lifetime, so graphs already have data when the panel opens.
    init() {
        Task {
            while true {
                sample()
                try? await Task.sleep(for: .seconds(Self.interval))
            }
        }
    }

    private func sample() {
        let now = ContinuousClock.now
        let seconds = (now - lastSample) / .seconds(1)
        lastSample = now

        if let ticks = Stats.readCPUTicks() {
            if let lastTicks {
                cpu = Stats.cpuLoad(from: lastTicks, to: ticks).total
                cpuHistory.append(cpu)
            }
            lastTicks = ticks
        }

        if let pages = Stats.readMemoryPages() {
            memoryUsed = Stats.memoryUsed(pages, pageSize: UInt64(getpagesize()))
        }

        let net = Stats.readNetBytes()
        if let lastNet {
            download = Stats.rate(from: lastNet.received, to: net.received, seconds: seconds)
            upload = Stats.rate(from: lastNet.sent, to: net.sent, seconds: seconds)
            downloadHistory.append(download)
            uploadHistory.append(upload)
        }
        lastNet = net

        battery = Stats.battery(from: Stats.readBatteryProperties())
    }
}
