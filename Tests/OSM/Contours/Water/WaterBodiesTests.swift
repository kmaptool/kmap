import XCTest

@testable import kmap

final class WaterBodiesTests: XCTestCase {
    private func water(_ lat: (Double, Double), _ lon: (Double, Double)) -> WaterBodies {
        let corners = [(lat.0, lon.0), (lat.0, lon.1), (lat.1, lon.1), (lat.1, lon.0), (lat.0, lon.0)]
        var bodies = WaterBodies()
        bodies.add(WaterRing(points: corners.flatMap { [Float($0.0), Float($0.1)] }, part: .pond))
        return bodies
    }

    /// The cells of a degree have the first row and column of the next one.
    func testARingJustPastTheEdgeIsOfTheDegreeToo() {
        let near = 0.5 / Double(WaterCells.perDegree), far = 2 / Double(WaterCells.perDegree)
        for (past, count) in [(near, 1), (far, 0)] {
            let bodies = water((45 + past, 45.1), (35 + past, 35.1))
            XCTAssertEqual(bodies.rings(in: 45, 35).count, 1)
            for (lat, lon) in [(44, 35), (45, 34), (44, 34)] {
                XCTAssertEqual(bodies.rings(in: lat, lon).count, count, "\(past) \(lat) \(lon)")
            }
        }
    }

    /// As it is in the file, its longitudes are at both ends of the range.
    func testALakeAcross180IsOnBothSidesOfItAlone() throws {
        let bodies = water((65.2, 65.4), (179.7, -179.8))
        for lon in [-179, 0, 178] { XCTAssertTrue(bodies.rings(in: 65, lon).isEmpty, "\(lon)") }
        let west = try XCTUnwrap(WaterMask(cellAt: 65, 179, water: bodies))
        let east = try XCTUnwrap(WaterMask(cellAt: 65, -180, water: bodies))
        for (lon, isWet) in [(179.6, false), (179.8, true), (180, true)] {
            XCTAssertEqual(west.isWater(lat: 65.3, lon: lon), isWet, "\(lon)")
        }
        for (lon, isWet) in [(-180.0, true), (-179.9, true), (-179.7, false)] {
            XCTAssertEqual(east.isWater(lat: 65.3, lon: lon), isWet, "\(lon)")
        }
        // Of 2 extracts.
        var both = WaterBodies()
        both.add(contentsOf: bodies)
        XCTAssertEqual(both.rings(in: 65, -180).map(\.points), bodies.rings(in: 65, -180).map(\.points))
    }

    func testALakeAt180IsAtTheEastEdgeOfTheLastDegree() throws {
        let mask = try XCTUnwrap(WaterMask(cellAt: 65, 179, water: water((65.2, 65.4), (-180, -179.9))))
        XCTAssertTrue(mask.isWater(lat: 65.3, lon: 180))
        XCTAssertFalse(mask.isWater(lat: 65.3, lon: 179.99))
    }
}
