import XCTest

@testable import kmap

final class WayTilesTests: XCTestCase {
    func testAWayIsInASetInATileOrBeyondTheMap() {
        var sets = TileSets()
        let table = IDTable(expecting: 2)
        table.append(10, 3)
        table.append(11, WayTiles.spans)
        table.append(13, AreaNames.outside(on: [.north, .west]))
        table.append(14, 0)
        table.append(15, WayTiles.near(3))
        table.seal()
        let set = sets.intern([1, 2])
        let ways = WayTiles(several: [11: set, 14: TileSets.empty], one: table)
        XCTAssertEqual(ways.place(of: 10), .tile(3))
        XCTAssertEqual(ways.place(of: 15), .near(3))
        XCTAssertEqual(ways.place(of: 11), .set(set))
        XCTAssertEqual(ways.place(of: 12), .absent)
        XCTAssertEqual(ways.place(of: 13), .beyond([.north, .west]))
        XCTAssertEqual(ways.place(of: 14), .set(TileSets.empty), "the set goes before the tile")
    }
}
