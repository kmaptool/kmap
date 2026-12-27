import XCTest

@testable import kmap

final class AreaHitsTests: XCTestCase {
    private func hits(_ areas: [UInt16]) -> AreaHits {
        var hits = AreaHits()
        for area in areas { hits.add(area) }
        return hits
    }

    func testAnAreaIsHeldOnceAndThePastNinthNotAtAll() {
        XCTAssertEqual(hits([3, 1, 3]).count, 2)
        XCTAssertEqual(hits(Array(0..<12)).count, AreaHits.capacity)
        XCTAssertTrue(hits([3, 1]).contains(1))
        XCTAssertFalse(hits([3, 1]).contains(2))
    }

    func testTheCommonAreasAreThoseInBoth() {
        XCTAssertEqual(hits([3, 1, 5]).common(with: hits([5, 9, 3])).sorted, [3, 5])
        XCTAssertEqual(hits([3]).common(with: hits([4])).count, 0)
    }

    func testTheSameAreasInOrderAreEqualAndHashAlike() {
        let first = hits([9, 2, 7, 4, 1]), second = hits([1, 4, 7, 9, 2])
        XCTAssertEqual(first.sorted, [1, 2, 4, 7, 9])
        XCTAssertNotEqual(first, second)
        XCTAssertEqual(first.inOrder, second.inOrder)
        XCTAssertEqual(Set([first.inOrder, second.inOrder]).count, 1)
    }
}
