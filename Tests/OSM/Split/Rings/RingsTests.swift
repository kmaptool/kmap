import XCTest

@testable import kmap

final class RingsTests: XCTestCase {
    private func square(_ low: Int32, _ high: Int32) -> [MapPoint] {
        [(low, low), (low, high), (high, high), (high, low), (low, low)].map { MapPoint(lat: $0.0, lon: $0.1) }
    }

    private func tile(_ low: Int32, _ high: Int32) -> TileArea {
        TileArea(minLat: low, minLon: low, maxLat: high, maxLon: high)
    }

    func testARingClaimsTheTilesItCrossesAndThoseItEncloses() {
        let rings = Rings(closed: [square(0, 1000)])
        XCTAssertTrue(rings.claims(tile(400, 500)), "enclosed")
        XCTAssertTrue(rings.claims(tile(900, 1100)), "crossed")
        XCTAssertTrue(rings.claims(tile(-100, 1100)), "inside the tile")
        XCTAssertFalse(rings.claims(tile(1200, 1300)))
    }

    func testATileInAHoleIsNotClaimed() {
        let rings = Rings(closed: [square(0, 1000), square(300, 700)])
        XCTAssertFalse(rings.claims(tile(400, 500)))
        XCTAssertTrue(rings.claims(tile(100, 200)))
        XCTAssertTrue(rings.claims(tile(600, 800)), "on the hole's edge")
    }

    func testAnOpenChainClaimsByItsBoxAndSoDoesARingMissingANode() {
        let chain = Rings(closed: [], open: [MapPoint(lat: 0, lon: 0), MapPoint(lat: 100, lon: 100)])
        XCTAssertTrue(chain.claims(tile(40, 50)))
        XCTAssertFalse(chain.claims(tile(101, 200)))
        XCTAssertFalse(Rings(closed: []).claims(tile(0, 10)), "nothing claims nothing")

        // Node 4 of the ring is in no file.
        let coords = RingCoords([
            1: MapPoint(lat: 0, lon: 0), 2: MapPoint(lat: 0, lon: 90), 3: MapPoint(lat: 90, lon: 90)
        ])
        let broken = Rings(of: [10], refs: [10: [1, 2, 3, 4, 1]], coords: coords)
        let offTheRing = TileArea(minLat: 70, minLon: 10, maxLat: 80, maxLon: 20)
        XCTAssertTrue(broken.claims(offTheRing), "by its box")
        XCTAssertFalse(
            Rings(closed: [[(0, 0), (0, 90), (90, 90), (0, 0)].map { MapPoint(lat: $0.0, lon: $0.1) }]).claims(
                offTheRing
            )
        )
    }
}
