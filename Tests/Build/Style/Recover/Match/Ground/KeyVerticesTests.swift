import XCTest

@testable import kmap

final class KeyVerticesTests: MatchTestCase {
    func testALineHasItsEndsAndItsFarthestBend() {
        // 1 to 4 along a parallel, by way of 2 bends: 102 is 1 step off the line, 203 is 2.
        XCTAssertEqual(KeyVertices([1, 102, 203, 4].map(cell)).cells, [1, 4, 203].map(cell))
    }

    func testAStraightLineHasItsEnds() {
        XCTAssertEqual(KeyVertices([1, 2, 3].map(cell)).cells, [1, 3].map(cell))
    }

    func testARingIsTheSameWhereverItStarts() {
        let ring: [Int64] = [1, 5, 305, 201]
        let whole = Set([1, 305].map(cell))
        for start in ring.indices {
            let turned = Array(ring[start...] + ring[..<start])
            let keys = KeyVertices((turned + [turned[0]]).map(cell)).cells
            XCTAssertEqual(keys.count, 3)
            XCTAssertTrue(whole.isSubset(of: keys) || Set([5, 201].map(cell)).isSubset(of: keys), "\(start)")
        }
    }

    func testAPlaceIsItsOwnVertex() {
        XCTAssertEqual(KeyVertices([cell(1)]).cells, [cell(1)])
        XCTAssertEqual(KeyVertices([cell(1), cell(1)]).cells, [cell(1)])
        XCTAssertEqual(KeyVertices([]).cells, [])
    }
}
