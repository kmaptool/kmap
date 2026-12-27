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

    func testOnlyTheIDsOfTheListAreHeld() {
        XCTAssertEqual([0, 1, 2, 9, 10].map { IDSearch.holds($0, in: [1, 5, 9]) }, [false, true, false, true, false])
        XCTAssertFalse(IDSearch.holds(1, in: []))
    }

    func testARangeHoldsAnIDAtItsEdgesToo() {
        let ids: [Int64] = [10, 20]
        for (range, isHeld) in [(1...9, false), (1...10, true), (11...19, false), (20...30, true), (21...30, false)] {
            XCTAssertEqual(IDSearch.holdsAny(of: Int64(range.lowerBound)...Int64(range.upperBound), in: ids), isHeld)
        }
    }
}
