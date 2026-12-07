import Testing
@testable import MenuStatsCore

@Test func historyXPositionRightAlignsNewestSample() {
    #expect(History.xPosition(index: 0, count: 1, length: 120) == 119)
    #expect(History.xPosition(index: 2, count: 3, length: 120) == 119)
    #expect(History.xPosition(index: 0, count: 3, length: 120) == 117)
}

@Test func historyXPositionFullHistoryStartsAtZero() {
    #expect(History.xPosition(index: 0, count: 120, length: 120) == 0)
    #expect(History.xPosition(index: 119, count: 120, length: 120) == 119)
}

@Test func historyXPositionNeverGoesNegative() {
    #expect(History.xPosition(index: 0, count: 150, length: 120) == 0)
}

@Test func historyIndexInvertsXPosition() {
    #expect(History.index(position: 119, count: 3, length: 120) == 2)
    #expect(History.index(position: 10, count: 3, length: 120) == 0)
    #expect(History.index(position: 200, count: 3, length: 120) == 2)
    #expect(History.index(position: 5, count: 0, length: 120) == nil)
}
