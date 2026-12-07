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

@Test(.requiresRealHardware) func readDiskBytesIsNonZeroOnThisMac() { #expect(Stats.readDiskBytes().read > 0) }

@Test func volumeIgnoresZeroImportantUsageCapacity() {
    let values = VolumeValues(name: "SSD", total: 1000, availableImportant: 0, available: 854)
    #expect(Stats.volume(path: "/Volumes/SSD", values: values)?.available == 854)
}

@Test func volumeIsNilWhenNoAvailableCapacityIsReported() {
    #expect(Stats.volume(path: "/Volumes/X", values: VolumeValues(name: "X", total: 1000)) == nil)
    let zero = VolumeValues(name: "X", total: 1000, availableImportant: 0)
    #expect(Stats.volume(path: "/Volumes/X", values: zero) == nil)
}

@Test func volumeWithUnknownInternalFlagIsExternal() {
    let unknown = VolumeValues(name: "Img", total: 100, available: 10)
    #expect(Stats.volume(path: "/Volumes/Img", values: unknown)?.isInternal == false)
    let internalDisk = VolumeValues(name: "HD", total: 100, available: 10, isInternal: true)
    #expect(Stats.volume(path: "/", values: internalDisk)?.isInternal == true)
}

@Test func volumesSortByNameAsFinderDoes() {
    func v(_ name: String) -> Volume {
        Volume(name: name, path: "/Volumes/\(name)", total: 100, available: 40, isInternal: false,
               isRemovable: true, isStartup: false)
    }
    let result = Stats.visibleVolumes([v("Disk 10"), v("backup"), v("Disk 2")])
    #expect(result.map(\.name) == ["backup", "Disk 2", "Disk 10"])
}

@Test func networkMountsUseMountTableFiguresAndAreNeverQueried() {
    var queried: [String] = []
    let result = Stats.volumes(from: [
        Mount(path: "/", isLocal: true, isBrowsable: true, total: 1, available: 1),
        Mount(path: "/Volumes/share", isLocal: false, isBrowsable: true, total: 1_000, available: 250),
        Mount(path: "/Volumes/empty", isLocal: false, isBrowsable: true, total: 0, available: 0),
        Mount(path: "/dev", isLocal: true, isBrowsable: false, total: 10, available: 0)
    ]) { path in
        queried.append(path)
        return VolumeValues(name: "HD", total: 500, available: 100, isInternal: true, isRoot: true)
    }
    #expect(queried == ["/"])
    #expect(result.map(\.name) == ["HD", "share"])
    #expect(result.first?.total == 500)
    #expect(result.last == Volume(name: "share", path: "/Volumes/share", total: 1_000, available: 250,
                                  isInternal: false, isRemovable: false, isStartup: false))
}
