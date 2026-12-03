import XCTest

@testable import kmap

final class RunStringsTests: XCTestCase {
    func testStringsAreNumberedInTheOrderFirstMet() {
        let made = block(["", "highway", "residential", "name"] + (0..<100).map { "w\($0)" })
        var numbers = RunStrings(), strings: [String] = []
        numbers.open(for: made)
        func number(_ source: Int32) -> Int32 { numbers.number(of: source, in: made, among: &strings) }
        XCTAssertEqual([1, 2, 3, 1].map(number), [0, 1, 2, 0])
        // Numbers the block does not hold share 1 entry.
        XCTAssertEqual([99_999, -5].map(number), [3, 3])
        // Past the table's first size.
        XCTAssertEqual((4..<104).map { number(Int32($0)) }, Array(4..<104))
        XCTAssertEqual([103, 1].map(number), [103, 0])
        XCTAssertEqual(strings, ["highway", "residential", "name", ""] + (0..<100).map { "w\($0)" })
    }

    func testTheNextBlockNumbersItsOwn() {
        let first = block(["", "a", "b"]), second = block(["", "b", "a"])
        var numbers = RunStrings(), strings: [String] = []
        numbers.open(for: first)
        XCTAssertEqual(numbers.number(of: 1, in: first, among: &strings), 0)
        numbers.open(for: second)
        strings = []
        XCTAssertEqual(numbers.number(of: 1, in: second, among: &strings), 0)
        XCTAssertEqual(strings, ["b"])
    }
}
