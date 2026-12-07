import Testing
@testable import MenuStatsCore

@Test func diskBytesParseStatistics() {
    #expect(Stats.diskBytes(from: ["Bytes (Read)": 10, "Bytes (Write)": 20]) == DiskBytes(read: 10, written: 20))
    #expect(Stats.diskBytes(from: [:]) == nil)
}

@Test func volumeIsNilWhenCapacityMissing() {
    #expect(Stats.volume(path: "/Volumes/USB", values: VolumeValues(name: "USB")) == nil)
    #expect(Stats.volume(path: "/Volumes/USB", values: VolumeValues(name: "USB", total: 0)) == nil)
}

@Test func volumeFallsBackToPlainAvailableCapacity() {
    let values = VolumeValues(name: "HD", total: 100, available: 30)
    #expect(Stats.volume(path: "/", values: values)?.available == 30)
}

@Test func visibleVolumesHideSystemAndSortStartupFirst() {
    func v(_ name: String, _ path: String, isInternal: Bool, startup: Bool = false) -> Volume {
        Volume(name: name, path: path, total: 100, available: 40, isInternal: isInternal,
               isRemovable: !isInternal, isStartup: startup)
    }
    let result = Stats.visibleVolumes([
        v("USB", "/Volumes/USB", isInternal: false),
        v("Data", "/System/Volumes/Data", isInternal: true),
        v("Macintosh HD", "/", isInternal: true, startup: true)
    ])
    #expect(result.map(\.name) == ["Macintosh HD", "USB"])
    #expect(result[0].used == 60)
    #expect(result[0].fraction == 0.6)
}

@Test func readVolumesIncludesStartupVolume() { #expect(Stats.readVolumes().contains { $0.isStartup }) }

@Test func readDiskBytesIsNonZeroOnThisMac() { #expect(Stats.readDiskBytes().read > 0) }
