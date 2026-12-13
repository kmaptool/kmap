import XCTest

@testable import kmap

final class BuildChoicesZoomPlanTests: XCTestCase {
    /// The windows of a plan are rungs of its own ladder.
    func testAPlanIsTakenOnlyForItsLevels() {
        let mine = ZoomPlan(id: "p1", name: "Mine", levelsID: LevelsProfile.smooth.id)
        var choices = BuildChoices()
        XCTAssertEqual(choices.zoomPlan(among: [mine]), .asMeasured)
        choices.zoomPlanID = "p1"
        XCTAssertEqual(choices.zoomPlan(among: [mine]), mine)
        XCTAssertEqual(choices.zoomPlan(among: []), .asMeasured, "deleted")
        choices.levelsID = LevelsProfile.standard.id
        XCTAssertEqual(choices.zoomPlan(among: [mine]), .standard)
    }
}
