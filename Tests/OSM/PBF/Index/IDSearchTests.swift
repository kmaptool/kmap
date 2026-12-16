import XCTest

@testable import kmap

final class IDSearchTests: XCTestCase {
    func testTheSearchStaysWithinItsRange() {
        let ids: [Int64] = [1, 3, 5, 7, 9]
        ids.withUnsafeBufferPointer { ids in
            XCTAssertEqual(IDSearch.lowerBound(of: 4, in: ids, within: 0..<5), 2)
            XCTAssertEqual(IDSearch.lowerBound(of: 10, in: ids, within: 0..<5), 5)
            XCTAssertEqual(IDSearch.lowerBound(of: 7, in: ids, within: 0..<3), 3, "past the range")
            XCTAssertEqual(IDSearch.lowerBound(of: 1, in: ids, within: 0..<0), 0)
        }
    }
}
