import XCTest

@testable import kmap

final class CellTableTests: XCTestCase {
    func testACellHasItsEntriesInTheOrderGiven() {
        var numbers = SplitMix64(state: 3)
        let keys = (0..<2000).map { _ in Int64.random(in: -300...300, using: &numbers) << 32 }
        let table = CellTable(keys: keys, values: (0..<2000).map { Int32($0) })
        for row in Int64(-310)...310 {
            let key = row << 32
            let expected = keys.indices.filter { keys[$0] == key }.map { Int32($0) }
            XCTAssertEqual(Array(table.run(key)), expected)
            XCTAssertEqual(table.contains(key), !expected.isEmpty)
        }
    }

    func testATableOfNothingHoldsNothing() {
        XCTAssertFalse(CellTable(keys: []).contains(0))
        XCTAssertTrue(CellTable(keys: []).run(0).isEmpty)
    }
}
