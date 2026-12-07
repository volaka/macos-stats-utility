import Testing
@testable import MenuStatsCore

@Test func networkDetailsHaveBsdNameWhenPresent() {
    if let details = Stats.readNetworkDetails() {
        #expect(!details.bsdName.isEmpty)
        #expect(!details.displayName.isEmpty)
    }
}

@Test func netDeltaSumsPerInterfaceBeyondThirtyTwoBits() {
    let old = ["en0": NetBytes(received: 30_000_000_000, sent: 5), "en1": NetBytes(received: 10, sent: 10)]
    let new = ["en0": NetBytes(received: 30_000_000_100, sent: 8), "en1": NetBytes(received: 11, sent: 12)]
    #expect(Stats.netDelta(from: old, to: new) == NetBytes(received: 101, sent: 5))
}

@Test func netDeltaIgnoresAResetInterfaceButCountsTheOthers() {
    let old = ["en0": NetBytes(received: 5_000_000_000, sent: 900), "en1": NetBytes(received: 10, sent: 10)]
    let new = ["en0": NetBytes(received: 40, sent: 7), "en1": NetBytes(received: 15, sent: 11)]
    #expect(Stats.netDelta(from: old, to: new) == NetBytes(received: 5, sent: 1))
}

@Test func netDeltaIgnoresInterfacesThatComeAndGo() {
    let old = ["en0": NetBytes(received: 1_000, sent: 1_000)]
    let new = ["en5": NetBytes(received: 9_000_000, sent: 9_000_000)]
    #expect(Stats.netDelta(from: old, to: new) == NetBytes(received: 0, sent: 0))
    #expect(Stats.netDelta(from: [:], to: old) == NetBytes(received: 0, sent: 0))
}

@Test(.requiresRealHardware) func readNetBytesListsPhysicalInterfacesOnly() {
    let bytes = Stats.readNetBytes()
    #expect(!bytes.isEmpty)
    #expect(bytes.keys.allSatisfy { $0.hasPrefix("en") })
}
