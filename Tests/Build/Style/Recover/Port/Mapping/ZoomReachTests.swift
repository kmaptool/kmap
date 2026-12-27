import XCTest

@testable import kmap

final class ZoomReachTests: XCTestCase {
    private let reach = ZoomReach(finest: 24, coarsest: 20)

    func testAReachCoversWhatLiesInside() {
        XCTAssertTrue(reach.covers(reach))
        XCTAssertTrue(reach.covers(ZoomReach(finest: 23, coarsest: 21)))
        XCTAssertFalse(reach.covers(ZoomReach(finest: 25, coarsest: 21)))
        XCTAssertFalse(reach.covers(ZoomReach(finest: 23, coarsest: 19)))
    }

    func testTheDistanceCountsBothEnds() {
        XCTAssertEqual(reach.distance(to: ZoomReach(finest: 22, coarsest: 23)), 5)
        XCTAssertEqual(reach.distance(to: reach), 0)
    }
}
