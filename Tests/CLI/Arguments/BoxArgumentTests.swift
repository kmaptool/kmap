import XCTest

@testable import kmap

final class BoxArgumentTests: XCTestCase {
    func test4NumbersAreABox() {
        let box = BBox(minLon: 1.4, minLat: 42.4, maxLon: 1.6, maxLat: 42.6)
        XCTAssertEqual(BoxArgument.of("42.4,1.4,42.6,1.6"), box)
        XCTAssertEqual(BoxArgument.of("42.4, 1.4, 42.6, 1.6"), box)
    }

    func testAWordAmongTheNumbersIsNotSkipped() {
        for text in ["", "1,2,3", "1,2,3,4,5", "1,x,2,3,4", "1,,2,3", "1,2,3,x", "1,2,3,inf", "1,2,nan,4"] {
            XCTAssertNil(BoxArgument.of(text), text)
        }
    }

    func testCornersTheWrongWayRoundOrOffTheEarthAreNoBox() {
        for text in [
            "43,2,42,3", "42,3,43,2", "42,1,42,2", "42,1,43,1", "-91,0,0,1", "0,0,91,1", "1e300,1,1e301,2",
            "0,-181,1,0", "0,181,1,182", "0,0,1,361"
        ] {
            XCTAssertNil(BoxArgument.of(text), text)
        }
        let world = BBox(minLon: -180, minLat: -90, maxLon: 180, maxLat: 90)
        for text in ["-90,-180,90,180", "-90,20,90,380"] { XCTAssertEqual(BoxArgument.of(text), world, text) }
        XCTAssertEqual(BoxArgument.of("-20,176,-12,183")?.maxLon, 183, "over the 180th meridian")
    }
}
