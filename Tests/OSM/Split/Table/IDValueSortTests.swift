import XCTest

@testable import kmap

final class IDValueSortTests: XCTestCase {
    private func sorted(keepingFirst: Bool) -> (ids: [Int64], values: [UInt16], disagreeing: [Int64]) {
        var ids: [Int64] = [5, 1, 5, 3, 1, 9], values: [UInt16] = [0, 1, 2, 3, 4, 5]
        let disagreeing = IDValueSort.sort(&ids, &values, keepingFirst: keepingFirst)
        return (ids, values, disagreeing)
    }

    func testValuesFollowTheirIDsAndARepeatKeepsItsFirstOrLast() {
        XCTAssertEqual(sorted(keepingFirst: true).ids, [1, 3, 5, 9])
        XCTAssertEqual(sorted(keepingFirst: true).values, [1, 3, 0, 5])
        XCTAssertEqual(sorted(keepingFirst: false).ids, [1, 3, 5, 9])
        XCTAssertEqual(sorted(keepingFirst: false).values, [4, 3, 2, 5])
        XCTAssertEqual(sorted(keepingFirst: true).disagreeing, [1, 5])
    }

    func testNothingSortsToNothing() {
        var ids: [Int64] = [], values: [UInt16] = []
        XCTAssertEqual(IDValueSort.sort(&ids, &values, keepingFirst: true), [])
        XCTAssertTrue(ids.isEmpty && values.isEmpty)
    }
}
