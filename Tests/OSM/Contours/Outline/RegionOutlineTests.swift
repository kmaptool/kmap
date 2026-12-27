import XCTest

@testable import kmap

final class RegionOutlineTests: XCTestCase {
    func testAHoleIsNoGround() {
        let hole = OutlineRing(isHole: true, points: [(178, -17), (179, -17), (179, -18)])
        let parts = [
            OutlineRing(points: [(-180, -14), (-176.3, -16), (-180, -24)]),
            OutlineRing(points: [(180, -14), (172.8, -20), (174.9, -9.8)])
        ]
        XCTAssertEqual(
            RegionOutline(rings: parts + [hole]).grounds.map(\.box),
            [
                BBox(minLon: -180, minLat: -24, maxLon: -176.3, maxLat: -14),
                BBox(minLon: 172.8, minLat: -20, maxLon: 180, maxLat: -9.8)
            ]
        )
    }

    func testAHoleIsNotOfTheGround() {
        func box(_ low: Double, _ high: Double, isHole: Bool = false) -> OutlineRing {
            OutlineRing(isHole: isHole, points: [(low, low), (high, low), (high, high), (low, high)])
        }
        let outline = RegionOutline(rings: [box(0, 10), box(4, 6, isHole: true)])
        XCTAssertTrue(outline.contains(lat: 2, lon: 2))
        XCTAssertFalse(outline.contains(lat: 5, lon: 5))
        XCTAssertFalse(outline.contains(lat: 12, lon: 5))
    }

    func testAnOutlinePast180DegHasTheGroundBeyondIt() {
        let outline = RegionOutline(rings: [OutlineRing(points: [(170, 0), (190, 0), (190, 10), (170, 10)])])
        XCTAssertTrue(outline.contains(lat: 5, lon: 175))
        XCTAssertTrue(outline.contains(lat: 5, lon: -175))
        XCTAssertFalse(outline.contains(lat: 5, lon: -165))
        // Of a road that runs past it too.
        XCTAssertTrue(outline.contains(lat: 5, lon: 185) && outline.contains(lat: 5, lon: -185))
        XCTAssertFalse(outline.contains(lat: 5, lon: 195) || outline.contains(lat: 5, lon: -195))
    }
}
