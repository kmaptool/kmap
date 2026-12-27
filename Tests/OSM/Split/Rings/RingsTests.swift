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

    func testARingWithoutItsFirstPointAgainIsClosed() {
        // The side to the east closes it.
        let rings = Rings(closed: [Array(square(0, 1000)[2...3]) + square(0, 1000)[0...1]])
        XCTAssertTrue(rings.claims(tile(400, 500)))
        XCTAssertFalse(rings.claims(TileArea(minLat: 400, minLon: 1100, maxLat: 500, maxLon: 1200)))
    }

    /// The outer ring begins on 1 side of 180 deg, the hole on the other.
    func testRingsAcrossTheSeamClaimWhatTheyEnclose() {
        let half = MapUnits.halfCircle
        func ring(_ low: Int32, _ high: Int32, from start: Int) -> [MapPoint] {
            let corners = [(low, low), (low, high), (high, high), (high, low)].map { lat, lon in
                MapPoint(lat: lat, lon: lon < 0 ? lon + half : lon - half)
            }
            return Array(corners[start...] + corners[...start])
        }
        func tile(_ minLat: Int32, _ minLon: Int32) -> TileArea {
            TileArea(minLat: minLat, minLon: minLon, maxLat: minLat + 100, maxLon: minLon + 100)
        }
        for start in 0..<4 {
            let rings = Rings(closed: [ring(-5000, 5000, from: start), ring(-1000, 1000, from: 3 - start)])
            for lon in [half - 3000, half - 100, -half, 3000 - half] { XCTAssertTrue(rings.claims(tile(2000, lon))) }
            for lon in [half - 500, half - 100, -half, 400 - half] { XCTAssertFalse(rings.claims(tile(0, lon))) }
            for lon in [half - 6000, 6000 - half, 0] { XCTAssertFalse(rings.claims(tile(2000, lon))) }
        }
        let chain = Rings(closed: [], open: [MapPoint(lat: 0, lon: half - 500), MapPoint(lat: 50, lon: 500 - half)])
        XCTAssertTrue(chain.claims(tile(0, half - 100)))
        XCTAssertTrue(chain.claims(tile(0, -half)))
        XCTAssertFalse(chain.claims(tile(0, 0)), "not the long way round")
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
