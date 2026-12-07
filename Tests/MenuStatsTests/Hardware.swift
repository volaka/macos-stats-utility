import Foundation
import Testing

/// True on CI and inside virtual machines, which have no GPU statistics, internal drive or battery.
private let isVirtualOrCI: Bool = {
    var present: Int32 = 0
    var size = MemoryLayout<Int32>.size
    let isVirtual = sysctlbyname("kern.hv_vmm_present", &present, &size, nil, 0) == 0 && present == 1
    return isVirtual || ProcessInfo.processInfo.environment["CI"] != nil
}()

extension Trait where Self == ConditionTrait {
    /// For tests that read the machine they run on and expect what only a real Mac reports.
    static var requiresRealHardware: Self { .disabled(if: isVirtualOrCI, "needs real Mac hardware") }
}
