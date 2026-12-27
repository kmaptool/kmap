import XCTest

@testable import kmap

final class HGTFolderLockTests: XCTestCase {
    func testOneWriterIsInAFolderAtATime() throws {
        let folder = try scratchFolder()
        let inside = Locked(0), together = Counter()
        DispatchQueue.concurrentPerform(iterations: 16) { _ in
            HGTFolderLock.holding(folder) {
                let count = inside.withLock { inside in
                    inside += 1
                    return inside
                }
                if count != 1 { together.increment() }
                Thread.sleep(forTimeInterval: 0.002)
                inside.withLock { $0 -= 1 }
            }
        }
        XCTAssertEqual(together.value, 0)
    }

    /// Of another process, for which a lock of threads does nothing.
    func testTheLockIsAFileToo() throws {
        let folder = try scratchFolder(), lock = FolderLock.url("landing-", for: folder)
        XCTAssertEqual(HGTFolderLock.holding(folder) { HeldLock(trying: lock)?.isHeld ?? false }, false)
        XCTAssertEqual(HeldLock(trying: lock)?.isHeld, true)
    }
}
