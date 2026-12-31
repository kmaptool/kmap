import XCTest

@testable import kmap

@MainActor
final class BuildScreenTests: XCTestCase {
    /// There is no way back to a build once left.
    func testOnlyControlCStopsABuildUnderWay() async {
        let ctx = AppContext(), pipeline = PipelineFixture.pipeline(), screen = BuildScreen(pipeline: pipeline)
        for key in [KeyEvent.esc, .enter, .char("l")] {
            if case .none = screen.handle(key, ctx: ctx) {} else { XCTFail("\(key)") }
            XCTAssertFalse(pipeline.snapshot().cancelled)
        }
        if case .none = screen.handle(.ctrl("c"), ctx: ctx) {} else { XCTFail("the screen stays") }
        XCTAssertTrue(pipeline.snapshot().cancelled)
    }
}
