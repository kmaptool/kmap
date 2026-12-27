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
}
