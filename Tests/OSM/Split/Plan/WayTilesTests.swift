import XCTest

@testable import kmap

final class WayTilesTests: XCTestCase {
    func testAWayGivesItsSetOrItsTileAndAnAbsentOneNothing() {
        var sets = TileSets()
        let table = IDTable(expecting: 2)
        table.append(10, 3)
        table.append(11, WayTiles.spans)
        table.append(13, WayTiles.nowhere)
        table.seal()
        let ways = WayTiles(several: [11: sets.intern([1, 2])], one: table)
        var tiles: Set<UInt16> = []
        XCTAssertTrue(ways.insert(tilesOf: 10, into: &tiles, named: sets))
        XCTAssertEqual(tiles, [3])
        XCTAssertTrue(ways.insert(tilesOf: 11, into: &tiles, named: sets))
        XCTAssertEqual(tiles, [1, 2, 3])
        XCTAssertFalse(ways.insert(tilesOf: 12, into: &tiles, named: sets), "in no input")
        XCTAssertFalse(ways.insert(tilesOf: 13, into: &tiles, named: sets), "beyond the map")
        XCTAssertEqual(tiles, [1, 2, 3])
    }
}
