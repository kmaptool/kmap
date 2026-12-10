import XCTest

@testable import kmap

final class CoarseLatticeTests: XCTestCase {
    func testQuantizedCellsMeetAcrossTheZeroLines() {
        func cell(_ lat: Int32, _ lon: Int32) -> UInt64 {
            UInt64(UInt32(bitPattern: lat)) << 32 | UInt64(UInt32(bitPattern: lon))
        }
        func halves(_ q: UInt64) -> (Int32, Int32) {
            (Int32(bitPattern: UInt32(truncatingIfNeeded: q >> 32)), Int32(bitPattern: UInt32(truncatingIfNeeded: q)))
        }
        let west = halves(CoarseLattice.quantize(cell(5, -1), shift: 4))
        let east = halves(CoarseLattice.quantize(cell(5, 0), shift: 4))
        XCTAssertEqual(east.1 - west.1, 1)
        let south = halves(CoarseLattice.quantize(cell(-1, 7), shift: 4))
        let north = halves(CoarseLattice.quantize(cell(0, 7), shift: 4))
        XCTAssertEqual(north.0 - south.0, 1)
    }
}
