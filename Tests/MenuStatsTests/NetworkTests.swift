import Testing
@testable import MenuStatsCore

@Test func networkDetailsHaveBsdNameWhenPresent() {
    if let details = Stats.readNetworkDetails() {
        #expect(!details.bsdName.isEmpty)
        #expect(!details.displayName.isEmpty)
    }
}
