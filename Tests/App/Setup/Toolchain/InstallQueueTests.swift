import XCTest

@testable import kmap

@MainActor
final class InstallQueueTests: XCTestCase {
    func testAnInstallWaitsForThoseThatOverlapItAndCameFirst() async {
        let queue = InstallQueue()
        XCTAssertTrue(queue.admit(.mkgmap))
        _ = queue.begin(.mkgmap)
        XCTAssertTrue(queue.admit(.sea), "it overlaps nothing")
        XCTAssertFalse(queue.admit(.patch))
        XCTAssertFalse(queue.admit(.java), "the patch is before it")
        XCTAssertEqual(queue.blockers(of: .patch), [.mkgmap])
        XCTAssertEqual(queue.blockers(of: .java), [.patch])
        XCTAssertNil(queue.takeReady())
        queue.finish(.mkgmap)
        XCTAssertEqual(queue.takeReady(), .patch)
        _ = queue.begin(.patch)
        XCTAssertNil(queue.takeReady(), "Java waits for it now")
        queue.finish(.patch)
        XCTAssertEqual(queue.takeReady(), .java)
        XCTAssertFalse(queue.isBusy)
    }

    func testAStopEmptiesTheQueue() async {
        let queue = InstallQueue()
        let job = queue.begin(.mkgmap)
        job.task = Task { try? await Task.sleep(nanoseconds: 60_000_000_000) }
        _ = queue.admit(.patch)
        queue.stopAll()
        XCTAssertEqual(queue.waiting, [])
        XCTAssertEqual(job.task?.isCancelled, true)
    }
}
