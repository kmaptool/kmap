import XCTest

@testable import kmap

final class BuildEndTests: XCTestCase {
    func testTheStageAFailureHappenedInIsMarked() {
        let build = PipelineFixture.context()
        build.board.set(.download, .running, "downloading")
        let failure = BuildEnd(context: build).close(error: DownloadError.badStatus(502))
        XCTAssertNil(build.board.stages.first { $0.status == .running }, "nothing may still be spinning")
        XCTAssertEqual(build.board.status(of: .download), .failed)
        XCTAssertEqual(failure, ErrorWords.of(DownloadError.badStatus(502)))
        XCTAssertFalse(build.control.wasCancelled)
    }

    func testTheStagesThatFinishedKeepTheirTicks() {
        let build = PipelineFixture.context()
        build.board.set(.preflight, .done, "ready")
        build.board.set(.download, .running, "downloading")
        _ = BuildEnd(context: build).close(error: DownloadError.badStatus(502))
        XCTAssertEqual(build.board.status(of: .preflight), .done, "a later failure is not its own")
        XCTAssertEqual(build.board.status(of: .download), .failed)
    }

    func testACancelMarksTheStageItFellOnAndIsNoFailure() {
        let build = PipelineFixture.context()
        build.board.set(.compile, .running, "compiling")
        build.control.cancel()
        XCTAssertNil(BuildEnd(context: build).close(error: CancellationError()))
        XCTAssertEqual(build.board.status(of: .compile), .failed)
        XCTAssertTrue(build.control.wasCancelled)
        XCTAssertTrue(build.log.snapshot().contains { $0.text == "build cancelled" })
    }

    func testACancellationFromWithinIsACancel() {
        let build = PipelineFixture.context()
        XCTAssertNil(BuildEnd(context: build).close(error: CancellationError()))
        XCTAssertTrue(build.control.wasCancelled)
    }

    func testABuildThatEndedWellLeavesNoCrossesBehind() {
        let build = PipelineFixture.context()
        build.board.set(.preflight, .done, "ready")
        XCTAssertNil(BuildEnd(context: build).close(error: nil))
        XCTAssertNil(build.board.stages.first { $0.status == .failed })
        XCTAssertTrue(build.log.snapshot().contains { $0.text == "build finished" })
    }

    /// With its maps in place.
    func testAStopAtTheLastStepDoesNotCount() {
        let build = PipelineFixture.context()
        build.control.cancel()
        XCTAssertNil(BuildEnd(context: build).close(error: nil))
        XCTAssertFalse(build.control.wasCancelled)
    }

    func testTheBoardIsClosedAfterwards() {
        let build = PipelineFixture.context()
        _ = BuildEnd(context: build).close(error: nil)
        build.board.set(.split, .running, "late")
        XCTAssertEqual(build.board.status(of: .split), .pending)
    }
}
