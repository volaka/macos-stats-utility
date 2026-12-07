public enum Metric: String, CaseIterable, Sendable, Identifiable {
    case cpu, gpu, memory, disk, network, battery

    public var id: String { rawValue }

    public var title: String {
        switch self {
        case .cpu: "CPU"
        case .gpu: "GPU"
        case .memory: "Memory"
        case .disk: "Disk"
        case .network: "Network"
        case .battery: "Battery"
        }
    }

    /// Static SF Symbol name; the battery's dynamic symbol comes from `Battery.symbol`.
    public var symbol: String {
        switch self {
        case .cpu: "cpu"
        case .gpu: "rectangle.3.group"
        case .memory: "memorychip"
        case .disk: "internaldrive"
        case .network: "network"
        case .battery: "battery.100percent"
        }
    }

    public var defaultEnabled: Bool { self != .battery }
}
