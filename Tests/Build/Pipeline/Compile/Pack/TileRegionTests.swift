import XCTest

@testable import kmap

final class TileRegionTests: XCTestCase {
    func testATileBetweenRegionsGoesWithTheNearest() {
        let regions = TileRegion(regions: [region("here", box(44, 45, 33, 34)), region("there", box(50, 51, 6, 7))])
        XCTAssertEqual(regions.id(of: box(45.5, 46, 34.5, 35)), "here")
    }

    /// Such a tile may span the empty ground between them.
    func testATileOverTheGapGoesWithTheRegionItOverlapsMost() {
        let regions = TileRegion(regions: [
            region("andorra", box(42.42, 42.66, 1.41, 1.79)), region("monaco", box(43.72, 43.75, 7.40, 7.44))
        ])
        XCTAssertEqual(regions.id(of: box(42.30, 43.07, 1.41, 7.60)), "andorra")
        XCTAssertEqual(regions.id(of: box(43.07, 43.77, 1.41, 7.60)), "monaco")
    }

    func testARegionInsideTheBoxOfItsNeighbourKeepsItsTiles() {
        // A notch where Andorra is.
        var spain = region("spain", box(36, 43.8, -9.3, 3.3))
        spain.rings = [
            RegionRing([
                (lon: -9.3, lat: 36), (lon: 3.3, lat: 36), (lon: 3.3, lat: 42.4), (lon: 1.4, lat: 42.4),
                (lon: 1.4, lat: 42.7), (lon: 3.3, lat: 42.7), (lon: 3.3, lat: 43.8), (lon: -9.3, lat: 43.8)
            ])
        ]
        XCTAssertFalse(spain.holds(lat: 42.55, lon: 1.6))
        XCTAssertTrue(spain.holds(lat: 40, lon: -3))
        let andorra = region("andorra", box(42.42, 42.66, 1.41, 1.79))
        for regions in [[spain, andorra], [andorra, spain]] {
            XCTAssertEqual(TileRegion(regions: regions).id(of: box(42.3, 42.8, 1.3, 1.9)), "andorra")
        }
    }

    func testTheSmallerOfThoseThatHoldTheTileWins() {
        let small = region("small", box(44.2, 44.8, 33.2, 33.8)), large = region("large", box(40, 50, 30, 40))
        for regions in [[small, large], [large, small]] {
            XCTAssertEqual(TileRegion(regions: regions).id(of: box(44.4, 44.6, 33.4, 33.6)), "small")
        }
    }

    func testNoRegionsHaveNoTiles() {
        XCTAssertNil(TileRegion(regions: []).id(of: box(44, 45, 33, 34)))
    }

    private func box(_ minLat: Double, _ maxLat: Double, _ minLon: Double, _ maxLon: Double) -> BBox {
        BBox(minLon: minLon, minLat: minLat, maxLon: maxLon, maxLat: maxLat)
    }

    private func region(_ id: String, _ box: BBox) -> Region {
        Region(id: id, name: id, parentID: nil, pbfURL: nil, bbox: box, boxes: [box])
    }
}
