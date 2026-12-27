import XCTest

@testable import kmap

final class StatementIndexTests: XCTestCase {
    func testAnObjectMeetsItsStatementsOnceAndInOrder() {
        var index = StatementIndex()
        index.add(0, asking: [("a", "1"), ("b", nil)])
        index.add(1, asking: nil)
        index.add(2, asking: [("a", "2")])
        index.add(3, asking: [("a", nil)])
        XCTAssertEqual(index.met(by: ["a": "1", "b": "x"]), [0, 1, 3])
        XCTAssertEqual(index.met(by: ["c": "1"]), [1])
    }

    func testAChangedTagBringsInOnlyWhatIsBelow() {
        var index = StatementIndex()
        for at in 0..<4 { index.add(at, asking: [("a", at % 2 == 0 ? "1" : nil)]) }
        XCTAssertEqual(index.met([3, 5], after: 1, by: "a", "1"), [2, 3, 5])
    }
}
