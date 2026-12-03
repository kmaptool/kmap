import XCTest

@testable import kmap

final class RingClaimsTests: XCTestCase {
    func testARingClaimsWhatItEnclosesAndTheBandBesideIt() {
        let corners = [(0, 0), (0, 5000), (5000, 5000), (5000, 0)].map { MapPoint(lat: $0.0, lon: $0.1) }
        var record = RelationRecord()
        record.memberWays = [10]
        record.directTiles = [2]
        func tile(_ minLon: Int32) -> TileArea {
            TileArea(minLat: 2048, minLon: minLon, maxLat: 4096, maxLon: minLon + 2048)
        }
        func claims(overlap: Int32) -> [Set<UInt16>] {
            RingClaims(
                relations: [20: record],
                refs: [10: [1, 2, 3, 4, 1]],
                coords: RingCoords(Dictionary(uniqueKeysWithValues: corners.enumerated().map { (Int64($0 + 1), $1) })),
                areas: [tile(2048), tile(6144), tile(20480)],
                shapeOverlap: overlap
            ).tiles(of: [20, 99])
        }
        XCTAssertEqual(claims(overlap: 0), [[0, 2], []], "its own tile stays, an unknown relation has none")
        XCTAssertEqual(claims(overlap: 2048), [[0, 1, 2], []])
    }

    func testATileAtTheSeamIsClaimedByARingAcrossIt() {
        let half = MapUnits.halfCircle
        let corners: [(Int32, Int32)] = [(0, -half), (0, -half + 900), (5000, -half + 900), (5000, -half)]
        var record = RelationRecord()
        record.memberWays = [10]
        func claims(overlap: Int32) -> [Set<UInt16>] {
            RingClaims(
                relations: [20: record],
                refs: [10: [1, 2, 3, 4, 1]],
                coords: RingCoords(
                    Dictionary(
                        uniqueKeysWithValues: corners.enumerated().map {
                            (Int64($0 + 1), MapPoint(lat: $1.0, lon: $1.1))
                        }
                    )
                ),
                areas: [TileArea(minLat: 2048, minLon: half - 2048, maxLat: 4096, maxLon: half)],
                shapeOverlap: overlap
            ).tiles(of: [20])
        }
        XCTAssertEqual(claims(overlap: 2048), [[0]])
        XCTAssertEqual(claims(overlap: 0), [[]])
    }
}
