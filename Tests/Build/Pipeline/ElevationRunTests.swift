import XCTest

@testable import kmap

final class ElevationRunTests: XCTestCase {
    func testSettlingPutsTheStagesOfTheElevationBack() async {
        let build = PipelineFixture.context(), elevation = ElevationRun(build)
        build.board.set(.elevation, .done)
        build.board.set(.elevationBuild, .running, "tracing")
        await elevation.settle(puttingStagesBack: false)
        XCTAssertEqual(build.board.status(of: .elevationBuild), .running, "a failure marks it")
        await elevation.settle(puttingStagesBack: true)
        XCTAssertEqual(build.board.status(of: .elevationBuild), .pending)
        XCTAssertEqual(build.board.status(of: .elevation), .done)
    }

    func testATaskStartedAfterAStopIsStoppedAtOnce() async throws {
        let build = PipelineFixture.context(), elevation = ElevationRun(build)
        build.control.cancel()
        let stage = ElevationStage(
            context: build,
            relief: Relief(build.recipe),
            lists: DEMTileLists(),
            terrain: Gate<[URL]>()
        )
        let task = elevation.start(stage, on: [])
        _ = try await settled(task, "the stopped task")
        XCTAssertTrue(task.isCancelled)
    }
}
