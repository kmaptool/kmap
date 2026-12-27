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

    func testALengthIsInWholeUnits() {
        let line = [(0, 0), (3, 4), (3, 14), (4, 15)]
            .map { GarminGrid.pack(latUnit: Int32($0.0), lonUnit: Int32($0.1)) }
        XCTAssertEqual(GarminGrid.length(of: line), 16)
        XCTAssertEqual(GarminGrid.length(of: line[1...2]), 10)
        XCTAssertEqual(GarminGrid.length(of: line.prefix(1)), 0)
    }

    func testAPlaceIsInsideARing() {
        // The letter L, 10 units wide.
        let ring = [(0, 0), (30, 0), (30, 10), (10, 10), (10, 30), (0, 30), (0, 0)]
            .map { GarminGrid.pack(latUnit: Int32($0.0) - 5, lonUnit: Int32($0.1) - 5) }
        for (lat, lon, isInside) in [
            (5, 5, true), (25, 5, true), (5, 25, true), (25, 25, false), (31, 5, false), (-1, 5, false), (5, -1, false)
        ] {
            let place = GarminGrid.pack(latUnit: Int32(lat) - 5, lonUnit: Int32(lon) - 5)
            XCTAssertEqual(GarminGrid.isInside(place, of: ring), isInside, "\(lat) \(lon)")
            XCTAssertEqual(GarminGrid.isInside(place, of: ring.reversed()), isInside)
        }
        XCTAssertFalse(GarminGrid.isInside(0, of: []))
        let triangle = [(0, 0), (30, 30), (0, 30), (0, 0)].map {
            GarminGrid.pack(latUnit: Int32($0.0), lonUnit: Int32($0.1))
        }
        XCTAssertTrue(GarminGrid.isInside(GarminGrid.pack(latUnit: 10, lonUnit: 20), of: triangle))
        XCTAssertFalse(GarminGrid.isInside(GarminGrid.pack(latUnit: 20, lonUnit: 10), of: triangle))
    }
}
