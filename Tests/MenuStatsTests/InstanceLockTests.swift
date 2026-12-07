import Foundation
import Testing
@testable import MenuStatsCore

@Test func onlyOneHolderOfTheInstanceLockAtATime() throws {
    let temp = TempDB()
    defer { withExtendedLifetime(temp) {} }
    let url = temp.directory.appending(path: "instance.lock")
    // Creates the folder: this runs before anything else has.
    guard case .acquired(let descriptor) = InstanceLock.acquire(at: url) else {
        Issue.record("the first instance did not get the lock")
        return
    }
    #expect(InstanceLock.acquire(at: url) == .heldElsewhere)
    close(descriptor)  // what the kernel does when the process dies
    guard case .acquired(let next) = InstanceLock.acquire(at: url) else {
        Issue.record("the lock was not released")
        return
    }
    close(next)
}

@Test func anUnusableLockLocationDoesNotCountAsAnotherInstance() throws {
    let temp = TempDB()
    defer { withExtendedLifetime(temp) {} }
    try FileManager.default.createDirectory(at: temp.directory, withIntermediateDirectories: true)
    try Data("x".utf8).write(to: temp.url)
    #expect(InstanceLock.acquire(at: temp.url.appending(path: "instance.lock")) == .unavailable)
}
