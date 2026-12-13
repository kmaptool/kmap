import XCTest

@testable import kmap

final class SplitAreasTests: XCTestCase {
    func testEveryLineIsAnAreaButTheCommentsAndTheEmptyOnes() throws {
        let areas = try SplitAreas.of(
            "# list\r\n63410001: 2048,4096 to 6144, 8192\r\n\r\n#  : 1,2 to 3,4\n2: -5,-6 to 7,8\n"
        )
        XCTAssertEqual(areas.map(\.minLat), [2048, -5])
        XCTAssertEqual(areas.map(\.minLon), [4096, -6])
        XCTAssertEqual(areas.map(\.maxLat), [6144, 7])
        XCTAssertEqual(areas.map(\.maxLon), [8192, 8])
    }

    func testItsOwnListIsRead() throws {
        let area = TileArea(minLat: 2048, minLon: -4096, maxLat: 6144, maxLon: 8192)
        let listing = TileListing(tiles: [SplitTile(mapID: "63410001", area: area, nodes: 1)], description: "")
        XCTAssertEqual(try SplitAreas.of(listing.areasList), [area])
    }

    func testALineThatIsNoAreaIsNamed() {
        for line in [
            "bad", "1: 1,2 to 3", "1: 1,x to 3,4", "1: 1,x,2 to 3,4", "1: 1,,2 to 3,4", "1: 99999999999,1 to 2,3"
        ] {
            XCTAssertThrowsError(try SplitAreas.of("# list\n1: 0,0 to 1,1\n" + line), line) {
                XCTAssertEqual($0 as? SplitAreasTrouble, SplitAreasTrouble(line: 3, text: line))
            }
        }
        XCTAssertEqual(ErrorWords.of(SplitAreasTrouble(line: 3, text: "bad")), "line 3 is not an area: bad")
    }
}
