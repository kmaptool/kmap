import XCTest

@testable import kmap

final class MapTilesTests: XCTestCase {
    private func tile(
        _ name: String,
        _ minLat: Double,
        _ minLon: Double,
        _ maxLat: Double,
        _ maxLon: Double
    ) -> TileBox {
        TileBox(name: name, box: BBox(minLon: minLon, minLat: minLat, maxLon: maxLon, maxLat: maxLat))
    }

    /// The overview has the box of the whole map and would cover every gap.
    func testTheOverviewIsLeftOutOfTheTiles() {
        let west = tile("63240001", 44, 33, 45, 34)
        let east = tile("63240002", 44, 35, 45, 36)
        let overview = tile("63240000", 44, 33, 45, 36)
        XCTAssertEqual(MapTiles.withoutOverview([overview, west, east]).map(\.name), ["63240001", "63240002"])
        XCTAssertEqual(MapTiles.withoutOverview([west]).map(\.name), ["63240001"])
        // The tile and the overview of a 1-tile map have the same box.
        let alone = tile("63240000", 44, 33, 45, 34)
        XCTAssertEqual(MapTiles.withoutOverview([alone, west]).count, 2)
    }

    /// The overview of Fiji goes over 180 deg.
    func testAnOverviewOverTheSeamIsLeftOut() {
        let west = tile("63240001", -19, 177, -16, 180)
        let east = tile("63240002", -19, -180, -16, -178)
        let overview = tile("63240000", -19, 177, -16, 182)
        XCTAssertEqual(MapTiles.withoutOverview([overview, west, east]).map(\.name), ["63240001", "63240002"])
    }
}
