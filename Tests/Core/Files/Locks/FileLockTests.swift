import XCTest

@testable import kmap

final class FileLockTests: XCTestCase {
    private func together(_ file: URL) -> Int {
        let inside = Locked((now: 0, most: 0))
        DispatchQueue.concurrentPerform(iterations: 8) { _ in
            FileLock.holding(file) {
                inside.withLock {
                    $0.now += 1
                    $0.most = max($0.most, $0.now)
                }
                Thread.sleep(forTimeInterval: 0.002)
                inside.withLock { $0.now -= 1 }
            }
        }
        return inside.withLock { $0.most }
    }

    func testOneHolderAtATime() throws {
        XCTAssertEqual(together(try scratchFolder().appendingPathComponent("a.lock")), 1)
    }

    /// Left by another user.
    func testAFileThatOpensOnlyToReadLocksToo() throws {
        let file = try scratchFolder().appendingPathComponent("a.lock")
        try FileTools.write(Data(), to: file)
        try FileManager.default.setAttributes([.posixPermissions: 0o444], ofItemAtPath: file.path)
        XCTAssertEqual(together(file), 1)
    }

    /// An import saves, and a save alone locks too.
    func testAThreadThatHoldsTheLockPassesItAgain() throws {
        let file = try scratchFolder().appendingPathComponent("a.lock")
        FileLock.holding(file) {
            FileLock.holding(file) {}
            XCTAssertTrue(HeldLock.isTaken(file), "still held after the inner one")
        }
        XCTAssertFalse(HeldLock.isTaken(file))
    }

    /// The spelling of a path may change once the file is there, as that of `/private/tmp`.
    func testTheLockIsPassedAgainByAnotherPathOfTheFile() throws {
        let folder = try scratchFolder(), real = folder.appendingPathComponent("real")
        Folders.ensure(real)
        var paths = [real.path, folder.path + "/real/../real"]
        #if !os(Windows)
        let link = folder.appendingPathComponent("link")
        try FileManager.default.createSymbolicLink(at: link, withDestinationURL: real)
        paths.append(link.path)
        #endif
        #if canImport(Darwin)
        paths.append(folder.path.hasPrefix("/private") ? real.path : "/private" + real.path)
        #endif
        for (number, path) in paths.enumerated() {
            let done = expectation(description: path), all = paths
            Thread.detachNewThread {
                // Not there yet for the outer one.
                FileLock.holding(URL(fileURLWithPath: path + "/\(number).lock")) {
                    for path in all { FileLock.holding(URL(fileURLWithPath: path + "/\(number).lock")) {} }
                }
                done.fulfill()
            }
            wait(for: [done], timeout: 10)
        }
    }

    func testAFailedWorkLeavesTheLock() throws {
        let file = try scratchFolder().appendingPathComponent("a.lock")
        struct Failure: Error {}
        XCTAssertThrowsError(try FileLock.holding(file) { try FileLock.holding(file) { throw Failure() } })
        XCTAssertFalse(HeldLock.isTaken(file))
        XCTAssertEqual(together(file), 1)
    }
}
