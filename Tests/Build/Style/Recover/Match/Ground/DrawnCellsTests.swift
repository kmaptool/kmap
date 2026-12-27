import XCTest

@testable import kmap

final class DrawnCellsTests: MatchTestCase {
    func testAPlaceIsHeldAsTheDetailLevelRoundsIt() {
        // 47 units apart are 2 places of a grid of 16.
        let rounded = GarminGrid.onLattice(cell(1), shift: 4)
        var dump = ElementDump()
        dump.cells = [rounded, cell(3)]
        dump.elements = [
            DumpedElement(kind: .point, type: 0x100, from: 0, count: 1),
            DumpedElement(kind: .line, type: 0x100, from: 1, count: 1)
        ]
        dump.resolutions = [20, 24]
        let points = DrawnCells(dump, .point)
        XCTAssertTrue(points.holds(cell(1)))
        XCTAssertFalse(points.holds(cell(2)))
        XCTAssertFalse(points.holds(cell(3)), "a line's")
        XCTAssertTrue(DrawnCells(dump, .line).holds(cell(3)))
    }

    /// The sea is made by the build too, but lakes may have its number.
    func testTheContoursHoldNothing() {
        var dump = ElementDump()
        dump.cells = [cell(1), cell(2)]
        dump.elements = [
            DumpedElement(kind: .line, type: 0x21, from: 0, count: 1),
            DumpedElement(kind: .area, type: 0x32, from: 1, count: 1)
        ]
        dump.resolutions = [24, 24]
        let lines = DrawnCells(dump, .line)
        XCTAssertFalse(lines.holds(cell(1)))
        XCTAssertTrue(CoveredGround(dump).holds(cell(1)))
        XCTAssertTrue(DrawnCells(dump, .area).holds(cell(2)))
    }
}
