import XCTest

@testable import kmap

final class GarminGridTests: XCTestCase {
    func testTheGridIsTheFormatsOwn() {
        XCTAssertEqual(GarminGrid.unit(0), 0)
        XCTAssertEqual(GarminGrid.unit(180), 1 << 23)
        XCTAssertEqual(GarminGrid.unit(-180), -(1 << 23))
        let step = 360.0 / Double(1 << 24)
        XCTAssertNotEqual(
            GarminGrid.cell(lat: 44, lon: 34),
            GarminGrid.cell(lat: 44 + step, lon: 34)
        )
    }

    func testTheAreaOfARingIsWhatItEncloses() {
        // A 10 by 20 unit rectangle, closed, either way round.
        let ring = [(0, 0), (10, 0), (10, 20), (0, 20), (0, 0)]
            .map { GarminGrid.pack(latUnit: Int32($0.0), lonUnit: Int32($0.1)) }
        XCTAssertEqual(GarminGrid.area(of: ring), 200)
        XCTAssertEqual(GarminGrid.area(of: Array(ring.reversed())), 200)
        XCTAssertEqual(GarminGrid.area(of: Array(ring.prefix(2))), 0, "an edge covers nothing")
    }
}
