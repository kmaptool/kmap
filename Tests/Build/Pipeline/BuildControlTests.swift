import XCTest

@testable import kmap

final class BuildControlTests: XCTestCase {
    func testAStopReachesEverythingThatHasToHearOfIt() {
        let control = BuildControl(), heard = Locked<[Int]>([])
        for number in 1...3 { control.onCancel { heard.withLock { $0.append(number) } } }
        let downloaders = [control.makeDownloader(Log()), control.makeDownloader(Log())]
        XCTAssertNoThrow(try control.stopIfCancelled())
        control.cancel()
        XCTAssertEqual(heard.withLock { $0 }, [1, 2, 3])
        XCTAssertEqual(downloaders.map(\.wasCancelled), [true, true])
        XCTAssertThrowsError(try control.stopIfCancelled()) { XCTAssertTrue($0 is CancellationError) }
    }

    /// Both orders are possible.
    func testWhatIsMadeAfterAStopIsStoppedAtOnce() async {
        let control = BuildControl(), heard = Locked(false)
        control.cancel()
        control.onCancel { heard.withLock { $0 = true } }
        XCTAssertTrue(heard.withLock { $0 })
        XCTAssertTrue(control.makeDownloader(Log()).wasCancelled)
        do {
            _ = try await control.makeRunner().run(TestShell.path, TestShell.arguments(.twoLines)) { _ in }
            XCTFail("it ran")
        } catch {
            XCTAssertThrowsError(try control.rethrowIfCancelled(error)) { XCTAssertTrue($0 is CancellationError) }
        }
    }

    func testOnlyAStopIsThrownOn() {
        let control = BuildControl()
        XCTAssertNoThrow(try control.rethrowIfCancelled(DownloadError.badStatus(502)))
        for stop: Error in [CancellationError(), ProcessRunError.cancelled, URLError(.cancelled)] {
            XCTAssertThrowsError(try control.rethrowIfCancelled(stop)) { XCTAssertTrue($0 is CancellationError) }
        }
        control.cancel()
        XCTAssertThrowsError(try control.rethrowIfCancelled(DownloadError.badStatus(502)))
    }

    func testAStopCanBeForgotten() {
        let control = BuildControl()
        control.cancel()
        control.forgetCancel()
        XCTAssertFalse(control.wasCancelled)
    }

    func testThreadsAreToldToStopWhileTheirWorkSettles() async {
        let control = BuildControl(), asked = control.stopAsked
        XCTAssertFalse(asked())
        let during = await control.settling { (asked(), control.wasCancelled) }
        XCTAssertTrue(during.0)
        XCTAssertFalse(during.1, "a settling build does not read as cancelled")
        XCTAssertFalse(asked())
        control.cancel()
        XCTAssertTrue(asked())
    }

    func testAStopFromWithinIsMarkedWithoutStoppingAgain() {
        let control = BuildControl(), stopped = Counter()
        control.onCancel { stopped.increment() }
        control.markCancelled()
        XCTAssertTrue(control.wasCancelled)
        XCTAssertEqual(stopped.value, 0)
    }

    func testAFullDiskEndsTheBuildToo() {
        let control = BuildControl()
        XCTAssertNoThrow(try control.rethrowIfFinal(DownloadError.badStatus(502)))
        XCTAssertThrowsError(try control.rethrowIfFinal(CancellationError()))
        XCTAssertThrowsError(try control.rethrowIfFinal(CocoaError(.fileWriteOutOfSpace))) {
            XCTAssertTrue(OutOfSpace.isCause(of: $0))
        }
    }
}
