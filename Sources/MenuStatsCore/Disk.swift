import Foundation
import IOKit

/// The struct, which the bare name `statfs` does not select: it is also a function.
private typealias MountEntry = statfs

public struct DiskBytes: Equatable, Sendable {
    public var read: UInt64
    public var written: UInt64

    public init(read: UInt64, written: UInt64) {
        self.read = read
        self.written = written
    }
}

/// Plain-value copy of the `URLResourceValues` we use (those properties are get-only, so tests can't build them).
public struct VolumeValues: Sendable {
    public var name: String?
    public var total: Int?
    public var availableImportant: Int64?
    public var available: Int?
    public var isInternal: Bool?
    public var isRemovable: Bool?
    public var isRoot: Bool?

    public init(name: String? = nil, total: Int? = nil, availableImportant: Int64? = nil, available: Int? = nil,
                isInternal: Bool? = nil, isRemovable: Bool? = nil, isRoot: Bool? = nil) {
        self.name = name
        self.total = total
        self.availableImportant = availableImportant
        self.available = available
        self.isInternal = isInternal
        self.isRemovable = isRemovable
        self.isRoot = isRoot
    }

    public init(_ values: URLResourceValues) {
        self.init(
            name: values.volumeName,
            total: values.volumeTotalCapacity,
            availableImportant: values.volumeAvailableCapacityForImportantUsage,
            available: values.volumeAvailableCapacity,
            isInternal: values.volumeIsInternal,
            isRemovable: values.volumeIsRemovable,
            isRoot: values.volumeIsRootFileSystem
        )
    }
}

/// One mount table entry, as the kernel already holds it: reading it never asks a file server.
struct Mount: Sendable {
    var path: String
    var isLocal: Bool
    var isBrowsable: Bool
    var total: UInt64
    var available: UInt64
}

public struct Volume: Equatable, Sendable, Identifiable {
    public var name: String
    public var path: String
    public var total: UInt64
    public var available: UInt64
    public var isInternal: Bool
    public var isRemovable: Bool
    public var isStartup: Bool

    public var used: UInt64 { total > available ? total - available : 0 }
    public var fraction: Double { total == 0 ? 0 : Double(used) / Double(total) }
    public var id: String { path }

    public init(name: String, path: String, total: UInt64, available: UInt64,
                isInternal: Bool, isRemovable: Bool, isStartup: Bool) {
        self.name = name
        self.path = path
        self.total = total
        self.available = available
        self.isInternal = isInternal
        self.isRemovable = isRemovable
        self.isStartup = isStartup
    }
}

extension Stats {
    public static func diskBytes(from statistics: [String: Any]) -> DiskBytes? {
        guard let read = (statistics["Bytes (Read)"] as? NSNumber)?.uint64Value,
              let written = (statistics["Bytes (Write)"] as? NSNumber)?.uint64Value
        else { return nil }
        return DiskBytes(read: read, written: written)
    }

    /// Sums the cumulative byte counters of every internal block-storage driver.
    /// "Internal" means the parent `IOBlockStorageDevice` reports
    /// `Protocol Characteristics` → `Physical Interconnect Location == "Internal"`.
    public static func readDiskBytes() -> DiskBytes {
        var total = DiskBytes(read: 0, written: 0)
        var iterator: io_iterator_t = 0
        guard IOServiceGetMatchingServices(kIOMainPortDefault, IOServiceMatching("IOBlockStorageDriver"), &iterator)
                == KERN_SUCCESS else { return total }
        defer { IOObjectRelease(iterator) }

        while case let driver = IOIteratorNext(iterator), driver != 0 {
            defer { IOObjectRelease(driver) }
            guard isInternalStorage(driver),
                  let statistics = registryProperty(driver, "Statistics") as? [String: Any],
                  let bytes = diskBytes(from: statistics)
            else { continue }
            total.read += bytes.read
            total.written += bytes.written
        }
        return total
    }

    private static func isInternalStorage(_ driver: io_registry_entry_t) -> Bool {
        var parent: io_registry_entry_t = 0
        guard IORegistryEntryGetParentEntry(driver, kIOServicePlane, &parent) == KERN_SUCCESS else { return false }
        defer { IOObjectRelease(parent) }
        let characteristics = registryProperty(parent, "Protocol Characteristics") as? [String: Any]
        return characteristics?["Physical Interconnect Location"] as? String == "Internal"
    }

    public static func volume(path: String, values: VolumeValues) -> Volume? {
        guard let name = values.name, let total = values.total, total > 0 else { return nil }
        // Some volumes (exFAT, network mounts) report 0 rather than nil for important-usage capacity.
        let important = values.availableImportant.flatMap { $0 > 0 ? Int($0) : nil }
        guard let available = important ?? values.available else { return nil }
        return Volume(
            name: name,
            path: path,
            total: UInt64(total),
            available: UInt64(max(available, 0)),
            isInternal: values.isInternal == true,
            isRemovable: values.isRemovable ?? false,
            isStartup: values.isRoot ?? (path == "/")
        )
    }

    public static func visibleVolumes(_ volumes: [Volume]) -> [Volume] {
        func rank(_ volume: Volume) -> Int { volume.isStartup ? 0 : volume.isInternal ? 1 : 2 }
        return volumes
            .filter { !$0.path.hasPrefix("/System/Volumes/") }
            .sorted {
                if rank($0) != rank($1) { return rank($0) < rank($1) }
                return $0.name.localizedStandardCompare($1.name) == .orderedAscending
            }
    }

    /// Local volumes are queried for their details. Network mounts only get the mount table's figures,
    /// because querying a server that has gone away can block for minutes.
    static func volumes(from mounts: [Mount], localValues: (String) -> VolumeValues?) -> [Volume] {
        let volumes = mounts.filter(\.isBrowsable).compactMap { mount -> Volume? in
            if mount.isLocal {
                return localValues(mount.path).flatMap { volume(path: mount.path, values: $0) }
            }
            guard mount.total > 0 else { return nil }
            return Volume(
                name: URL(filePath: mount.path, directoryHint: .isDirectory).lastPathComponent,
                path: mount.path, total: mount.total, available: mount.available,
                isInternal: false, isRemovable: false, isStartup: false)
        }
        return visibleVolumes(volumes)
    }

    /// Blocks while the disks answer, so call it off the main thread.
    public static func readVolumes() -> [Volume] {
        let keys: Set<URLResourceKey> = [
            .volumeNameKey, .volumeTotalCapacityKey, .volumeAvailableCapacityKey,
            .volumeAvailableCapacityForImportantUsageKey, .volumeIsInternalKey,
            .volumeIsRemovableKey, .volumeIsRootFileSystemKey
        ]
        return volumes(from: readMounts()) { path in
            let url = URL(filePath: path, directoryHint: .isDirectory)
            return (try? url.resourceValues(forKeys: keys)).map { VolumeValues($0) }
        }
    }

    /// `MNT_NOWAIT` returns the kernel's cached figures without contacting any filesystem.
    private static func readMounts() -> [Mount] {
        let count = getfsstat(nil, 0, MNT_NOWAIT)
        guard count > 0 else { return [] }
        let entries = [MountEntry](unsafeUninitializedCapacity: Int(count)) { buffer, filled in
            let size = Int32(MemoryLayout<MountEntry>.stride * buffer.count)
            filled = max(Int(getfsstat(buffer.baseAddress, size, MNT_NOWAIT)), 0)
        }
        return entries.map { entry in
            let path = withUnsafeBytes(of: entry.f_mntonname) { bytes in
                String(bytes: bytes.prefix { $0 != 0 }, encoding: .utf8) ?? ""
            }
            let blockSize = UInt64(entry.f_bsize)
            return Mount(
                path: path,
                isLocal: entry.f_flags & UInt32(MNT_LOCAL) != 0,
                isBrowsable: entry.f_flags & UInt32(MNT_DONTBROWSE) == 0,
                total: entry.f_blocks * blockSize,
                available: entry.f_bavail * blockSize)
        }
    }
}
