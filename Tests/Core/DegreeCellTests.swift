import XCTest

@testable import kmap

final class DegreeCellTests: XCTestCase {
    func testANameIsOfTheSouthWestCorner() {
        XCTAssertEqual(cell(44, 33).name, "N44E033")
        XCTAssertEqual(cell(-34, -71).name, "S34W071")
        XCTAssertEqual(cell(60, -2).name, "N60W002")
        XCTAssertEqual(cell(-9, 116).tileName, "S09E116.hgt")
        XCTAssertEqual(cell(0, 0).name, "N00E000", "the equator and the meridian are north and east")
    }

    func testAPlaceIsInTheCellSouthAndWestOfIt() {
        XCTAssertEqual(DegreeCell(holding: 44.9, 33.1), cell(44, 33))
        XCTAssertEqual(DegreeCell(holding: 44, 33), cell(44, 33))
        XCTAssertEqual(DegreeCell(holding: -33.1, -70.9), cell(-34, -71))
        XCTAssertEqual(DegreeCell(holding: -0.1, -0.1), cell(-1, -1))
        XCTAssertEqual(DegreeCell(holding: 65.5, 180), cell(65, -180))
        XCTAssertEqual(DegreeCell(holding: 65.5, -180), cell(65, -180))
    }

    func testANameReadsBack() {
        for cell in [cell(44, 33), cell(-34, -71), cell(0, 0), cell(-1, -1), cell(-90, 179), cell(89, -180)] {
            XCTAssertEqual(DegreeCell(name: cell.name), cell, cell.name)
            XCTAssertEqual(DegreeCell(file: cell.tileName.lowercased()), cell, cell.name)
        }
    }

    /// A folder of tiles has other files too.
    func testOtherNamesAreRefused() {
        for wrong in [
            "", "N44", "X44E033", "N44X033", "NAAE033", "N44E0AA", "N44E33", "N+4E033", "N90E000", "S91E000",
            "N44E180", "N44W181", "viewfinderHgtIndex_1.txt"
        ] {
            XCTAssertNil(DegreeCell(file: wrong), wrong)
        }
        XCTAssertNil(DegreeCell(name: "N44E033.hgt"))
    }

    func testNeighboursMeetAcross180() {
        XCTAssertEqual(cell(44, 179).offset(north: 1, east: 1), cell(45, -180))
        XCTAssertEqual(cell(44, -180).offset(north: -1, east: -1), cell(43, 179))
        XCTAssertEqual(cell(44, 33).offset(north: 0, east: 0), cell(44, 33))
    }
}
