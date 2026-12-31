import XCTest

@testable import kmap

/// Every test is `async`, as the test list on Linux cannot name a synchronous main-actor method.
@MainActor
final class RecoverSessionTests: XCTestCase {
    private let session = RecoverSession(img: URL(fileURLWithPath: "/tmp/x.img"))

    func testANewRunStartsItsStagesOver() async {
        session.progress.move(to: .deriving)
        session.start(AppContext())
        XCTAssertEqual(session.progress.snapshot.stage, .preparing)
        session.cancel()
    }

    func testAFailureAfterAReportIsBesideIt() async {
        session.report = report()
        session.fail("no region left")
        XCTAssertEqual(session.phase, .done)
        XCTAssertEqual(session.failure, "no region left")

        let first = RecoverSession(img: session.img)
        first.fail("no region left")
        XCTAssertEqual(first.phase, .failed)
        XCTAssertEqual(first.failure, "no region left")
    }

    /// The download waits for a clearing of the cache, and the stop ends the wait.
    func testAStoppedDownloadIsNoFailure() async throws {
        Folders.ensure(Paths.locks)
        let clearing = try XCTUnwrap(HeldLock(trying: CacheUseLock.file(elevation: false)))
        XCTAssertTrue(clearing.isHeld)
        defer { withExtendedLifetime(clearing) {} }
        for (report, phase) in [(nil, .cancelled), (report(), .done)] as [(RecoveryReport?, RecoverPhase)] {
            let session = RecoverSession(img: session.img)
            session.report = report
            session.download([region()], AppContext())
            XCTAssertEqual(session.phase, .downloading)
            session.cancel()
            await expectSettled { session.phase == phase }
            XCTAssertNil(session.failure)
        }
    }

    /// The work fails without mkgmap and a map.
    func testAStoppedReadingIsNoFailure() async {
        session.start(AppContext())
        session.cancel()
        await expectSettled { session.phase == .cancelled }
        XCTAssertNil(session.failure)
    }

    /// For the first download there is no report to go back to.
    func testANoToMoreGroundKeepsTheReport() async {
        session.decline()
        XCTAssertEqual(session.phase, .cancelled)
        session.report = report()
        session.fail("no region left")
        session.decline()
        XCTAssertEqual(session.phase, .done)
        XCTAssertNil(session.failure)
        XCTAssertTrue(session.hasStyle)
    }

    private func region() -> Region {
        let box = BBox(minLon: 40, minLat: 40, maxLon: 41, maxLat: 41)
        return Region(id: "zz-test", name: "ZZ", parentID: nil, pbfURL: nil, bbox: box, boxes: [box])
    }

    private func report() -> RecoveryReport {
        var report = RecoveryReport()
        report.style = "; recovered\n"
        report.share = 0.4
        return report
    }

    /// The key comes at the end of the work, before the next step.
    func testAStopHoldsForTheNextStep() async {
        session.start(AppContext())
        session.cancel()
        session.start(AppContext())
        XCTAssertEqual(session.phase, .cancelled)
    }

    func testAnErrorOfTheWorkIsAFailure() async {
        session.fail("of the last run")
        session.start(AppContext())
        XCTAssertNil(session.failure)
        await expectSettled(within: 60) { session.phase == .failed }
        XCTAssertNotNil(session.failure)
    }
}
