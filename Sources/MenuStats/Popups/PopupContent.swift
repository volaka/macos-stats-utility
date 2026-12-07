import MenuStatsCore
import SwiftUI

/// Popup body for a metric.
@MainActor @ViewBuilder
func popup(for metric: Metric, monitor: Monitor, interval: Double, openSettings: @escaping () -> Void) -> some View {
    switch metric {
    case .cpu: CPUPopup(monitor: monitor, interval: interval, openSettings: openSettings)
    case .gpu: GPUPopup(monitor: monitor, interval: interval, openSettings: openSettings)
    case .memory: MemoryPopup(monitor: monitor, interval: interval, openSettings: openSettings)
    case .disk: DiskPopup(monitor: monitor, interval: interval, openSettings: openSettings)
    case .network: NetworkPopup(monitor: monitor, interval: interval, openSettings: openSettings)
    case .battery: BatteryPopup(monitor: monitor, interval: interval, openSettings: openSettings)
    }
}
