import XCTest

@testable import kmap

final class RoadGridTests: XCTestCase {
    /// A cell of longitude narrows towards the poles, so a reach past 1 cell east or west takes
    /// more of them.
    func testTheCellsLookedThroughWidenWithReachAndLatitude() {
        // The default of 5 m is within 3 by 3 cells.
        XCTAssertTrue(RoadGrid.span(5, cell: RoadGrid.cellDegrees, lat: 45) == (1, 1))
        XCTAssertTrue(RoadGrid.span(0, cell: RoadGrid.cellDegrees, lat: 80) == (1, 1))
        // At 60 N 50 m is 2 cells of 28 m east and west, and 1 of 56 m north and south.
        XCTAssertTrue(RoadGrid.span(50, cell: RoadGrid.cellDegrees, lat: 60) == (1, 2))
        // Above 69 N the 200 m of a detour are more than a coarse cell from east to west.
        XCTAssertTrue(RoadGrid.span(200, cell: 0.005, lat: 50) == (1, 1))
        XCTAssertTrue(RoadGrid.span(200, cell: 0.005, lat: 72) == (1, 2))
        // Bounded at the pole.
        XCTAssertEqual(RoadGrid.span(50, cell: RoadGrid.cellDegrees, lat: 89.999).dx, 64)
        // A reach past every Int is bounded too.
        XCTAssertTrue(RoadGrid.span(1e30, cell: RoadGrid.cellDegrees, lat: 45) == (64, 64))
        XCTAssertTrue(RoadGrid.span(.infinity, cell: RoadGrid.cellDegrees, lat: 45) == (64, 64))
    }
}
