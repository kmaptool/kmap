import XCTest

@testable import kmap

final class ElevationProgressTests: XCTestCase {
    func testAPartWithNothingToDoTakesNoRoom() {
        // No contours and no DEM layer: the conversion is the whole bar.
        let build = PipelineFixture.context {
            $0.contours = false
            $0.demLayer = false
        }
        let progress = self.progress(build)
        progress.conversionStarted(4)
        let course = progress.course
        XCTAssertEqual(course.position(.convert, at: 0.5), 0.5, accuracy: 1e-9)
        XCTAssertEqual(course.position(.water), 1, accuracy: 1e-9)
        XCTAssertEqual(course.position(.summits), 1, accuracy: 1e-9)
    }

    func testEachCellConvertedMovesTheStage() {
        let build = PipelineFixture.context {
            $0.contours = false
            $0.demLayer = false
        }
        let progress = self.progress(build)
        progress.conversionStarted(4)
        build.board.set(.elevationBuild, .running)
        progress.cellConverted()
        progress.cellConverted()
        let stage = build.board.stages.first { $0.id == .elevationBuild }
        XCTAssertEqual(stage?.fraction ?? 0, 0.5, accuracy: 1e-9)
        XCTAssertEqual(stage?.detail, t("cells converted: %d/%d", 2, 4))
    }

    func testWithNothingConvertedTheBarHoldsNoRoomForIt() {
        let build = PipelineFixture.context {
            $0.contours = false
            $0.demLayer = false
        }
        let progress = self.progress(build)
        XCTAssertEqual(progress.course.position(.convert, at: 1), 0)
    }

    func testADownloadIsDoneOnlyWhereSomethingWasFetched() {
        for fetched in [false, true] {
            let build = PipelineFixture.context(), progress = self.progress(build)
            progress.downloadsFinished()
            XCTAssertEqual(build.board.status(of: .elevation), .pending, "it never began")
            build.board.set(.elevation, .running)
            if fetched { progress.fetchStarted() }
            progress.downloadsFinished()
            XCTAssertEqual(build.board.status(of: .elevation), fetched ? .done : .skipped)
        }
    }

    private func progress(_ build: BuildContext, bytes: Int64 = 1_073_741_824) -> ElevationProgress {
        ElevationProgress(context: build, relief: Relief(build.recipe), extractBytes: bytes)
    }
}
