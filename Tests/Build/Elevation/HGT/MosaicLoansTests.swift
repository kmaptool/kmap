import XCTest

@testable import kmap

/// Kept until the end, the decoded rasters of a region would not fit in memory.
final class MosaicLoansTests: XCTestCase {
    private let row = [cell(44, 33), cell(44, 34), cell(44, 35), cell(44, 36)]

    func testARasterIsDoneAfterItsLastNeighbour() {
        var loans = MosaicLoans(converting: Set(row))
        let done = row.map { cell in loans.release(cell) { _ in false }.filter(row.contains) }
        XCTAssertEqual(done.map(Set.init), [[row[0]], [row[1], row[0]], [row[2], row[1]], [row[3], row[2]]])
    }

    func testARasterWaitsForItsLastNeighbour() {
        var loans = MosaicLoans(converting: Set(row[..<3]))
        let done = [row[1], row[0], row[2]].map { cell in
            loans.release(cell) { _ in false }.filter { row.contains($0) && $0 != cell }
        }
        XCTAssertEqual(done.map(Set.init), [[], [], [row[1], row[3]]])
    }

    /// The last raster is of a cell converted before.
    func testARasterThatOnlyLendsIsDoneToo() {
        var loans = MosaicLoans(converting: Set(row[..<3]))
        let done = row[..<3].map { cell in loans.release(cell) { _ in false }.contains(row[3]) }
        XCTAssertEqual(done, [false, false, true])
    }

    func testAnyCellWithARasterMayBeConverted() {
        var loans = MosaicLoans(converting: nil)
        let first = loans.release(row[0]) { $0 == row[1] }, second = loans.release(row[1]) { row.contains($0) }
        XCTAssertEqual(first.filter(row.contains), [row[0]])
        XCTAssertEqual(Set(second.filter(row.contains)), [row[0], row[1]])
    }
}
