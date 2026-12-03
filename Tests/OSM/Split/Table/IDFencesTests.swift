import XCTest

@testable import kmap

final class IDFencesTests: XCTestCase {
    func testTheWindowHoldsTheIDWhereverItIs() {
        let ids = (0..<1000).map { Int64($0 * 3 + 10) }
        let fences = IDFences(over: ids, stride: 64)
        for (at, id) in ids.enumerated() {
            XCTAssertTrue(fences.window(of: id, among: ids.count)?.contains(at) == true, "id \(id)")
        }
        XCTAssertNil(fences.window(of: 9, among: ids.count), "below the first")
        XCTAssertEqual(fences.window(of: .max, among: ids.count)?.upperBound, 1000)
    }

    func testNoIDsHaveNoFences() {
        XCTAssertTrue(IDFences.none.isEmpty)
        XCTAssertNil(IDFences.none.window(of: 1, among: 0))
    }
}
