import XCTest

@testable import kmap

final class AreaLookupTests: XCTestCase {
    /// Wide enough for a middle clear of the band.
    private static let side = MapUnits.grain * 4

    private var twoAreas: [TileArea] {
        [
            TileArea(minLat: 0, minLon: 0, maxLat: Self.side, maxLon: Self.side),
            TileArea(
                minLat: 0,
                minLon: Self.side,
                maxLat: Self.side,
                maxLon: Self.side * 2
            )
        ]
    }

    func testAPointInsideAnAreaBelongsToThatOneAlone() {
        let lookup = AreaLookup(areas: twoAreas)
        let deep = Self.side / 2
        XCTAssertEqual(lookup.areas(at: MapPoint(lat: deep, lon: deep)).sorted, [0])
        XCTAssertEqual(lookup.areas(at: MapPoint(lat: deep, lon: Self.side + deep)).sorted, [1])
    }

    func testAPointOnASharedEdgeBelongsToBothNeighbours() {
        let lookup = AreaLookup(areas: twoAreas)
        XCTAssertEqual(lookup.areas(at: MapPoint(lat: Self.side / 2, lon: Self.side)).sorted, [0, 1])
    }

    func testACornerBelongsToEveryAreaThatTouchesIt() {
        let side = Self.side
        let areas = [
            TileArea(minLat: 0, minLon: 0, maxLat: side, maxLon: side),
            TileArea(minLat: 0, minLon: side, maxLat: side, maxLon: side * 2),
            TileArea(minLat: side, minLon: 0, maxLat: side * 2, maxLon: side),
            TileArea(minLat: side, minLon: side, maxLat: side * 2, maxLon: side * 2)
        ]
        let lookup = AreaLookup(areas: areas)
        XCTAssertEqual(lookup.areas(at: MapPoint(lat: side, lon: side)).sorted, [0, 1, 2, 3])
    }

    func testAPointBeyondEveryAreaBelongsToNone() {
        let lookup = AreaLookup(areas: twoAreas)
        let clear = TileOverlap.shape + 1
        XCTAssertEqual(
            shapeAreas(lookup, MapPoint(lat: Self.side / 2, lon: Self.side * 2 + clear)).count,
            0
        )
        XCTAssertEqual(shapeAreas(lookup, MapPoint(lat: -clear, lon: Self.side / 2)).count, 0)
    }

    /// The neighbour paints over it otherwise.
    func testAShapeJustOutsideAnAreaIsStillDeliveredToIt() {
        let lookup = AreaLookup(areas: twoAreas)
        let inside = TileOverlap.shape - 1
        let deep = Self.side / 2
        XCTAssertEqual(shapeAreas(lookup, MapPoint(lat: -inside, lon: deep)).sorted, [0])
        XCTAssertEqual(shapeAreas(lookup, MapPoint(lat: deep, lon: Self.side + inside)).sorted, [0, 1])
        XCTAssertEqual(shapeAreas(lookup, MapPoint(lat: deep, lon: Self.side - inside)).sorted, [0, 1])
    }

    func testTheBandDoesNotWidenWhereTheNodeItselfLives() {
        let lookup = AreaLookup(areas: twoAreas)
        let inside = TileOverlap.shape - 1
        let deep = Self.side / 2
        XCTAssertEqual(lookup.areas(at: MapPoint(lat: deep, lon: Self.side + inside)).sorted, [1])
        XCTAssertEqual(lookup.areas(at: MapPoint(lat: deep, lon: Self.side - inside)).sorted, [0])
        XCTAssertEqual(lookup.areas(at: MapPoint(lat: -inside, lon: deep)).count, 0)
    }

    func testTheBandStopsAtTheOverlap() {
        let lookup = AreaLookup(areas: twoAreas)
        let clear = TileOverlap.shape + 1
        let deep = Self.side / 2
        XCTAssertEqual(shapeAreas(lookup, MapPoint(lat: deep, lon: Self.side + clear)).sorted, [1])
        XCTAssertEqual(shapeAreas(lookup, MapPoint(lat: deep, lon: Self.side - clear)).sorted, [0])
    }

    func testTheShapeAnswerIsEveryTileWithinTheOverlap() {
        var random = SplitMix64(state: 7)
        let grain = MapUnits.grain
        func cuts() -> [Int32] {
            var at: [Int32] = [0]
            while at.last! < grain * 12 { at.append(at.last! + grain * Int32.random(in: 1...4, using: &random)) }
            return at
        }
        for _ in 0..<20 {
            let lats = cuts(), lons = cuts()
            var areas: [TileArea] = []
            for i in 1..<lats.count {
                for j in 1..<lons.count where Int.random(in: 0..<5, using: &random) > 0 {
                    areas.append(
                        TileArea(minLat: lats[i - 1], minLon: lons[j - 1], maxLat: lats[i], maxLon: lons[j])
                    )
                }
            }
            let lookup = AreaLookup(areas: areas)
            let margin = TileOverlap.shape
            for _ in 0..<2000 {
                var lat = Int32.random(in: -grain * 2..<grain * 18, using: &random)
                var lon = Int32.random(in: -grain * 2..<grain * 18, using: &random)
                // Lines and corners as well.
                if Bool.random(using: &random) { lat -= lat % grain }
                if Bool.random(using: &random) { lon -= lon % grain }
                var want = Set(lookup.areas(at: MapPoint(lat: lat, lon: lon)).sorted)
                for (index, area) in areas.enumerated()
                where lat >= area.minLat - margin && lat < area.maxLat + margin
                    && lon >= area.minLon - margin && lon < area.maxLon + margin
                {
                    want.insert(UInt16(index))
                }
                XCTAssertEqual(shapeAreas(lookup, MapPoint(lat: lat, lon: lon)).sorted, want.sorted(), "\(lat) \(lon)")
            }
        }
    }

    private func shapeAreas(_ lookup: AreaLookup, _ point: MapPoint) -> AreaHits {
        lookup.shapeAreas(at: point, widening: lookup.areas(at: point))
    }

    func testTheBandIsAsWideAsTheOverlapGiven() {
        let beside = MapPoint(lat: Self.side / 2, lon: Self.side + 1000)
        for (overlap, areas) in [(0, [1]), (128, [1]), (1000, [1]), (1001, [0, 1]), (2048, [0, 1])]
            as [(Int32, [UInt16])]
        {
            XCTAssertEqual(
                shapeAreas(AreaLookup(areas: twoAreas, shapeOverlap: overlap), beside).sorted,
                areas,
                "\(overlap)"
            )
        }
    }
}
