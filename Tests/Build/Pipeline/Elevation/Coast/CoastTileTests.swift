import XCTest

@testable import kmap

final class CoastTileTests: XCTestCase {
    func testTheCornerIsInUnitsOfAMap() {
        XCTAssertEqual(CoastTile(corner: "2031616_-32768".utf8), CoastTile(north: 62, east: -1))
        for corner in ["", "2031616", "a_b", "1_2_3", "_1", "1_-", "1_99999999999999999999"] {
            XCTAssertNil(CoastTile(corner: corner.utf8), corner)
        }
    }

    /// A tile is 0.703125 deg, and 64 of them are 45 deg.
    func testTheTilesOfACellCoverItAndNoMore() {
        let tiles = CoastTile.over(DegreeCell(lat: 44, lon: -1))
        XCTAssertEqual(tiles.map(\.north), [62, 62, 63, 63])
        XCTAssertEqual(tiles.map(\.east), [-2, -1, -2, -1])
        XCTAssertEqual(Set(CoastTile.over(DegreeCell(lat: 45, lon: 179)).map(\.north)), [64, 65])
        XCTAssertEqual(Set(CoastTile.over(DegreeCell(lat: 45, lon: 179)).map(\.east)), [254, 255])
        XCTAssertEqual(Set(CoastTile.over(DegreeCell(lat: 0, lon: -180)).map(\.east)), [-256, -255])
    }
}
