import XCTest

@testable import kmap

final class Tif2hgtCommandTests: XCTestCase {
    func testACellIsItsCornerSouthAndWestNegative() {
        for (name, lat, lon) in [("N44E034", 44, 34), ("S34W071", -34, -71), ("N05W001", 5, -1), ("S01E180", -1, 180)] {
            let corner = Tif2hgtCommand.corner(of: name)
            XCTAssertEqual(corner?.lat, lat, name)
            XCTAssertEqual(corner?.lon, lon, name)
        }
        for name in ["", "X1", "N4", "N91E001", "N01E181", "44E034", "NE", "N+42E+01"] {
            XCTAssertNil(Tif2hgtCommand.corner(of: name), name)
        }
    }
}
