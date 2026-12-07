import Foundation
import MenuStatsCore
import SwiftUI

struct CPUPopup: View {
    let monitor: Monitor
    let interval: Double
    let openSettings: () -> Void

    var body: some View {
        PopupScaffold(metric: .cpu, value: monitor.headerValue(for: .cpu), openSettings: openSettings) {
            HistoryChart(series: [.init(name: "CPU", values: monitor.cpuHistory.values, color: .blue)],
                         maxValue: 1, format: { Format.percent($0) }, interval: interval)
        } detail: {
            VStack(alignment: .leading, spacing: 8) {
                DetailRow(label: "User", value: Format.percent(monitor.cpu.user))
                DetailRow(label: "System", value: Format.percent(monitor.cpu.system))
                DetailRow(label: "Idle", value: Format.percent(monitor.cpu.idle))
                // Both sections reserve their space before the first detail sample so the popup
                // keeps one height for as long as it is open.
                cores
                processes
            }
        }
    }

    private var cores: some View {
        let loads = monitor.coreLoads.isEmpty
            ? Array(repeating: 0, count: ProcessInfo.processInfo.activeProcessorCount) : monitor.coreLoads
        // host_processor_info lists efficiency cores first, then performance cores.
        let split = monitor.coreLayout.map { min($0.efficiency, loads.count) }
            ?? (monitor.coreLoads.isEmpty ? loads.count / 3 : nil)
        return VStack(alignment: .leading, spacing: 4) {
            DetailHeading("Cores")
            if let split {
                HStack(alignment: .bottom, spacing: 12) {
                    coreGroup("Efficiency", Array(loads[..<split]))
                    coreGroup("Performance", Array(loads[split...]))
                }
            } else {
                coreGroup(nil, loads)
            }
        }
    }

    private func coreGroup(_ title: String?, _ loads: [Double]) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            HStack(spacing: 2) {
                ForEach(Array(loads.enumerated()), id: \.offset) { _, load in CoreBar(load: load) }
            }
            if let title { Text(title).font(.caption2).foregroundStyle(.secondary) }
        }
    }

    private var processes: some View {
        VStack(alignment: .leading, spacing: 4) {
            DetailHeading("Top processes")
            let top = Array(monitor.topProcesses.prefix(5))
            ForEach(0..<5, id: \.self) { index in
                if top.indices.contains(index) {
                    DetailRow(label: top[index].name, value: Format.percent(top[index].usage)).lineLimit(1)
                } else {
                    DetailRow(label: "\u{2014}", value: "\u{2014}")
                }
            }
        }
    }
}

private struct CoreBar: View {
    let load: Double

    var body: some View {
        ZStack(alignment: .bottom) {
            Capsule().fill(.secondary.opacity(0.2))
            Capsule().fill(.blue).frame(height: 28 * min(max(load, 0), 1))
        }
        .frame(width: 8, height: 28)
        .accessibilityLabel("Core load \(Format.percent(load))")
    }
}
