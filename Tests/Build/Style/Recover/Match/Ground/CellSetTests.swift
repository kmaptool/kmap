import XCTest

@testable import kmap

final class CellSetTests: XCTestCase {
    /// A long way that is not drawn would be drawn by chance.
    func testWhatWasPutInIsFoundAndNothingElse() {
        // A street of cells side by side, as they are on the ground.
        let cells = (0..<200_000).map { GarminGrid.cell(lat: 44 + Double($0) * 1e-4, lon: 34) }
        var set = CellSet(of: cells + cells.prefix(10), capacity: cells.count / 2)
        XCTAssertFalse(set.contains(cells[0]))
        for place in Array(0..<100_000) + Array(200_000..<200_010) { set.insert(at: place) }
        XCTAssertTrue(cells.prefix(100_000).allSatisfy(set.contains))
        XCTAssertFalse(cells.dropFirst(100_000).contains(where: set.contains))
    }

    func testTheCellOfNumberZeroIsACellToo() {
        XCTAssertFalse(CellSet([]).contains(0))
        XCTAssertFalse(CellSet([1]).contains(0))
        XCTAssertTrue(CellSet([0]).contains(0))
    }

    func testAFullTableHoldsAll() {
        for count in 1...40 {
            let cells = (1...UInt64(count)).map { $0 << 32 | $0 }
            let set = CellSet(cells)
            XCTAssertTrue(cells.allSatisfy(set.contains))
            XCTAssertFalse(set.contains(7))
        }
    }
}
