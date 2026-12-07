import Testing
@testable import MenuStatsCore

@Test func bytesUseDecimalUnits() {
    #expect(Format.bytes(512) == "512 B")
    #expect(Format.bytes(1_200) == "1.2 KB")
    #expect(Format.bytes(9_800_000_000) == "9.8 GB")
}

@Test func rateAppendsPerSecond() {
    #expect(Format.rate(1_200_000) == "1.2 MB/s")
}

@Test func percentRoundsToWholeNumber() {
    #expect(Format.percent(0.614) == "61%")
}

@Test func memoryUsesBinaryUnitsLikeActivityMonitor() {
    #expect(Format.memory(36 * 1024 * 1024 * 1024) == "36.0 GB")
}

@Test func bytesMoveToNextUnitWhenRoundingReachesIt() {
    #expect(Format.bytes(999_960) == "1.0 MB")
}

@Test func versionIsSemantic() {
    #expect(AppVersion.current.split(separator: ".").count == 3)
}

@Test func agoDescribesSampleAge() {
    #expect(Format.ago(seconds: 0) == "now")
    #expect(Format.ago(seconds: 12) == "12s ago")
    #expect(Format.ago(seconds: 125) == "2m 5s ago")
}

@Test func labelPercentHandlesMissingValue() {
    #expect(Format.labelPercent(nil) == "\u{2014}")
    #expect(Format.labelPercent(0.234) == "23%")
}

@Test func temperatureShowsOneDecimalOrADash() {
    #expect(Format.temperature(31.07) == "31.1 \u{00B0}C")
    #expect(Format.temperature(nil) == "\u{2014}")
}

@MainActor @Test func retentionPeriodsReadAsHoursOrDays() {
    #expect(Settings.allowedRetentions.map { Format.period(seconds: $0) } == ["1 hour", "1 day", "7 days"])
}
