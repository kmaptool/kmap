import XCTest

@testable import kmap

final class SplitAxisTests: RecipeTestCase {
    func testARegionIsCutAcrossItsLongerSideOnTheGroundNotInDegrees() {
        // A degree of longitude is shorter than a degree of latitude, near the pole much shorter.
        XCTAssertEqual(
            SplitAxis.best(for: BBox(minLon: 0, minLat: 0, maxLon: 10, maxLat: 5)),
            .longitude
        )
        XCTAssertEqual(
            SplitAxis.best(for: BBox(minLon: 0, minLat: 0, maxLon: 5, maxLat: 10)),
            .latitude
        )
        // Equal in degrees, but taller on the ground at 70 deg N.
        XCTAssertEqual(
            SplitAxis.best(for: BBox(minLon: 20, minLat: 69, maxLon: 24, maxLat: 73)),
            .latitude
        )
        XCTAssertEqual(SplitAxis.best(for: .empty), .longitude)
    }
}
