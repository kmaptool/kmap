import XCTest

@testable import kmap

@MainActor
final class BuildViewTests: XCTestCase {
    private let ctx = AppContext()

    private func rows(failure: String, height: Int) -> [Substring] {
        let screen = BuildScreen(pipeline: PipelineFixture.pipeline()), surface = Surface()
        var snapshot = screen.pipeline.snapshot()
        snapshot.finished = true
        snapshot.failure = failure
        surface.resize(80, height)
        surface.clear(ctx.theme.base)
        let view = BuildView(screen: screen, theme: ctx.theme, frame: 0)
        view.draw(snapshot, into: surface, rect: Rect(x: 0, y: 0, w: 80, h: height))
        return surface.asText().split(separator: "\n", omittingEmptySubsequences: false)
    }

    /// To the last row, with a mark where it is cut.
    func testAFailureHasAllTheRowsOfALowTerminal() async throws {
        let failure = (1...8).map { "reason \($0)" }.joined(separator: "\n")
        let first = try XCTUnwrap(rows(failure: failure, height: 60).firstIndex { $0.contains("reason 1") })
        let whole = rows(failure: failure, height: first + 8)
        XCTAssertEqual(whole.last.map(String.init), "reason 8")
        XCTAssertEqual(rows(failure: failure, height: first + 7).last.map(String.init), "reason 7…")
    }
}
