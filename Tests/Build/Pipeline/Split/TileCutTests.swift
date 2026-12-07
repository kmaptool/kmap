import XCTest

@testable import kmap

final class TileCutTests: XCTestCase {
    func testOnlyTheTilesNamedAreHalved() throws {
        let tiles = [tile(0), tile(8 * MapUnits.grain)]
        let next = try XCTUnwrap(TileCut(nodes: 1_000_000).halving([1], of: tiles))
        XCTAssertEqual(next.nodes, 1_000_000)
        XCTAssertEqual(next.areas?.count, 3)
        XCTAssertEqual(next.areas?.first, tiles[0].area)
    }

    func testATileTooSmallToHalveEndsTheCutting() {
        let least = MapTile(
            mapID: "1",
            area: TileArea(minLat: 0, minLon: 0, maxLat: MapUnits.grain, maxLon: MapUnits.grain),
            description: "",
            input: URL(fileURLWithPath: "/in")
        )
        XCTAssertNil(TileCut(nodes: 1_000_000).halving([0], of: [least]))
    }

    func testEveryTileTakesHalfTheNodesDownToALimit() {
        XCTAssertEqual(TileCut(nodes: 1_600_000).halvingAll()?.nodes, 800_000)
        XCTAssertNil(TileCut(nodes: 1_600_000).halvingAll()?.areas)
        XCTAssertNil(TileCut(nodes: 300_000).halvingAll())
    }

    private func tile(_ lon: Int32, width: Int32 = 8 * MapUnits.grain) -> MapTile {
        MapTile(
            mapID: "\(lon)",
            area: TileArea(minLat: 0, minLon: lon, maxLat: 2 * MapUnits.grain, maxLon: lon + width),
            description: "",
            input: URL(fileURLWithPath: "/in")
        )
    }
}
