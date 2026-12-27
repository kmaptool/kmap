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
        progress.conversionStarted(0, cells: 4)
        let course = progress.course
        XCTAssertEqual(course.position(.convert, at: 0.5), 0.5, accuracy: 1e-9)
        XCTAssertEqual(course.position(.water), 1, accuracy: 1e-9)
        XCTAssertEqual(course.position(.summits), 1, accuracy: 1e-9)
    }

    func testTheConversionsOfAllSourcesCount() {
        let build = PipelineFixture.context { $0.contours = true }
        let one = progress(build), more = progress(build)
        one.planned(conversions: [8])
        more.planned(conversions: [4, 0, 4])
        let whole = one.course.position(.convert, at: 1)
        XCTAssertTrue(0 < whole && whole < 1)
        XCTAssertEqual(more.course.position(.convert, at: 1), whole, accuracy: 1e-9)
    }

    func testEachCellConvertedMovesTheStage() {
        let build = PipelineFixture.context {
            $0.contours = false
            $0.demLayer = false
        }
        let progress = self.progress(build)
        progress.conversionStarted(0, cells: 4)
        build.board.set(.elevationBuild, .running)
        progress.cellConverted()
        progress.cellConverted()
        let stage = build.board.stages.first { $0.id == .elevationBuild }
        XCTAssertEqual(stage?.fraction ?? 0, 0.5, accuracy: 1e-9)
        XCTAssertEqual(stage?.detail, t("cells converted: %d/%d", 2, 4))
    }

    func testTheLastNumberIsShownLast() {
        for _ in 0..<50 {
            let build = PipelineFixture.context(), progress = self.progress(build)
            build.board.set(.elevationBuild, .running)
            progress.conversionStarted(0, cells: 64)
            DispatchQueue.concurrentPerform(iterations: 64) { _ in progress.cellConverted() }
            XCTAssertEqual(build.board.detail(of: .elevationBuild), t("cells converted: %d/%d", 64, 64))
        }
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

    /// A later source turned out to be needed.
    func testADownloadThatBeginsLateOpensTheStageAgain() {
        let build = PipelineFixture.context(), progress = self.progress(build)
        build.board.set(.elevation, .running)
        progress.fetchStarted()
        progress.downloadsFinished()
        progress.fetchStarted()
        XCTAssertEqual(build.board.status(of: .elevation), .running)
        progress.fetchFinished()
        XCTAssertEqual(build.board.status(of: .elevation), .done)
    }

    /// Before the conversion the tiles are not there.
    func testTheTilesAreCountedAtTheEnd() {
        for fetched in [false, true] {
            let build = PipelineFixture.context(), progress = self.progress(build)
            build.board.set(.elevation, .running, "5/5")
            if fetched { progress.fetchStarted() }
            progress.downloadsFinished()
            XCTAssertEqual(build.board.detail(of: .elevation), "5/5")
            progress.fetchFinished()
            let tiles = tn("%d elevation tile(s)", progress.relief.store.count())
            XCTAssertEqual(build.board.detail(of: .elevation), fetched ? tiles : tiles + " · " + t("cached"))
        }
    }

    private func progress(_ build: BuildContext, bytes: Int64 = 1_073_741_824) -> ElevationProgress {
        ElevationProgress(context: build, relief: Relief(build), extractBytes: bytes)
    }

    /// The sources follow each other on 1 bar.
    func testTheBarOfTheConversionGoesForwardOnly() {
        let build = PipelineFixture.context {
            $0.contours = false
            $0.demLayer = false
        }
        let progress = self.progress(build)
        build.board.set(.elevationBuild, .running)
        progress.planned(conversions: [2, 0, 6])
        func fraction() -> Double { build.board.stages.first { $0.id == .elevationBuild }?.fraction ?? -1 }
        var seen: [Double] = []
        for (source, cells) in [(0, 2), (2, 6)] {
            progress.conversionStarted(source, cells: cells)
            for _ in 0..<cells {
                progress.cellConverted()
                seen.append(fraction())
            }
        }
        for (at, fraction) in seen.enumerated() { XCTAssertEqual(fraction, Double(at + 1) / 8, accuracy: 1e-9) }
        XCTAssertEqual(
            build.board.stages.first { $0.id == .elevationBuild }?.detail,
            t("cells converted: %d/%d", 6, 6)
        )
    }
}
