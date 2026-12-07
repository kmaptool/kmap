import XCTest

@testable import kmap

final class BuildPipelineTests: XCTestCase {
    func testABuildRefusesAnOutputFolderAnotherHolds() async throws {
        let build = PipelineFixture.pipeline(workRoot: try scratchFolder())
        Paths.ensure(Paths.locks)
        let held = try XCTUnwrap(
            HeldLock(trying: FolderLock.url(FolderLock.outputPrefix, for: build.recipe.destinationDirectory))
        )
        await build.run()
        withExtendedLifetime(held) {}
        XCTAssertEqual(
            build.snapshot().failure,
            ErrorWords.of(BuildError.outputInUse(Paths.display(build.recipe.destinationDirectory)))
        )
    }

    func testTheBarNeverMovesBackwards() {
        let build = PipelineFixture.pipeline(), board = build.context.board
        board.set(.preflight, .done)
        board.set(.download, .done)
        board.set(.elevation, .skipped)
        board.set(.elevationBuild, .skipped)
        board.set(.split, .running, "cutting")
        board.detail(.split, "cutting", fraction: 0.8)
        let cut = build.snapshot().overall
        board.set(.split, .done)
        board.set(.split, .running, "starting")
        let again = build.snapshot()
        XCTAssertLessThan(again.rawOverall, cut, "the dip this test is about")
        XCTAssertGreaterThanOrEqual(again.overall, cut)

        board.set(.split, .done)
        board.set(.compile, .running, "preparing style")
        let preparing = build.snapshot().overall
        board.detail(.compile, "0/13 tile(s)", fraction: 0)
        XCTAssertEqual(build.snapshot().overall, preparing, "nothing measured, nothing counted")
        board.detail(.compile, "13/13 tile(s)", fraction: 0.9)
        XCTAssertGreaterThan(build.snapshot().overall, preparing)
    }
}
