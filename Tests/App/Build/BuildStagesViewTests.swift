import XCTest

@testable import kmap

final class BuildStagesViewTests: XCTestCase {
    @MainActor
    func testTheBranchIsDrawnBesideTheTrunk() async {
        let ctx = AppContext()
        let pipeline = PipelineFixture.pipeline()
        pipeline.context.board.set(.preflight, .done, "ready")
        pipeline.context.board.set(.download, .done, "3 extract(s)")
        pipeline.context.board.set(.elevation, .running, "76%", fraction: 0.76)
        pipeline.context.board.set(.split, .running, "starting")
        let surface = Surface()
        surface.resize(110, 40)
        surface.clear(ctx.theme.base)
        _ = BuildStagesView(stages: pipeline.snapshot().stages, theme: ctx.theme, frame: 0)
            .draw(into: surface, rect: Rect(x: 2, y: 2, w: 106, h: 36), y: 2)
        let rows = surface.asText().split(separator: "\n", omittingEmptySubsequences: false)
            .map(String.init)

        let branch = try? XCTUnwrap(rows.first { $0.contains(StageID.elevation.title) })
        let trunk = try? XCTUnwrap(rows.first { $0.contains(StageID.split.title) })
        guard let branch, let trunk else { return XCTFail("stages were not drawn") }

        XCTAssertTrue(branch.contains(String(Glyph.v)), branch)
        XCTAssertFalse(trunk.contains(String(Glyph.v)), trunk)
        let branchAt = branch.distance(
            from: branch.startIndex,
            to: branch.range(of: StageID.elevation.title)!.lowerBound
        )
        let trunkAt = trunk.distance(
            from: trunk.startIndex,
            to: trunk.range(of: StageID.split.title)!.lowerBound
        )
        XCTAssertEqual(branchAt - trunkAt, 2, "the branch should be indented by 2")
    }
}
