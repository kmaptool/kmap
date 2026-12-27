import XCTest

@testable import kmap

final class CoveredGroundTests: MatchTestCase {
    func testTheMapCoversTheSquaresItHasElementsIn() {
        var dump = ElementDump()
        XCTAssertFalse(CoveredGround(dump).holds(cell(1)))
        dump.cells = [cell(1)]
        dump.elements = [DumpedElement(kind: .line, type: 0x100, from: 0, count: 1)]
        dump.resolutions = [24]
        let covered = CoveredGround(dump)
        XCTAssertTrue(covered.holds(cell(1)))
        XCTAssertFalse(covered.holds(GarminGrid.cell(lat: 44.8, lon: 34)))
    }
}
