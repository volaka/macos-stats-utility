import Foundation

/// Keeps a second copy of the app from adding its own menu bar items and storing every sample again.
/// An `flock` on a file: the kernel drops it when the process ends, however it ends.
public enum InstanceLock: Equatable, Sendable {
    /// This process holds the lock for as long as the descriptor stays open.
    case acquired(Int32)
    case heldElsewhere
    /// The lock file cannot be used, which says nothing about other copies.
    case unavailable

    public static var defaultURL: URL {
        HistoryStore.defaultURL.deletingLastPathComponent().appending(path: "instance.lock")
    }

    public static func acquire(at url: URL) -> InstanceLock {
        try? FileManager.default.createDirectory(
            at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        let descriptor = open(url.path, O_RDWR | O_CREAT | O_CLOEXEC, 0o644)
        guard descriptor >= 0 else { return .unavailable }
        guard flock(descriptor, LOCK_EX | LOCK_NB) == 0 else {
            let isHeld = errno == EWOULDBLOCK
            close(descriptor)
            return isHeld ? .heldElsewhere : .unavailable
        }
        return .acquired(descriptor)
    }
}
