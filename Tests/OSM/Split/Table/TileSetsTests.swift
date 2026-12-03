import XCTest

@testable import kmap

final class TileSetsTests: XCTestCase {
    func testASetIsHeldOnceAndSorted() {
        var sets = TileSets()
        let first = sets.intern([5, 1, 3])
        XCTAssertEqual(sets.intern([3, 5, 1]), first)
        XCTAssertNotEqual(sets.intern([1, 3]), first)
        XCTAssertEqual(sets[first], [1, 3, 5])
        XCTAssertEqual(sets.intern([]), 0)
        XCTAssertEqual(sets.count, 3)
    }

    func testPackedSetsKeepTheirNumbers() {
        var sets = TileSets()
        let numbers = [sets.intern([4]), sets.intern([1, 2])]
        let packed = sets.packed()
        for number in numbers { XCTAssertEqual(Array(packed[Int(number)]), sets[number]) }
    }
}
