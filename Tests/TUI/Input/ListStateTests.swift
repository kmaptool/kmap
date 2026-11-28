import XCTest

@testable import kmap

/// The keys every list moves by, kept in 1 place.
final class ListStateTests: XCTestCase {
    func testEveryListMovesByTheSameKeys() {
        var list = ListState()
        XCTAssertTrue(list.navigate(.down, count: 30))
        XCTAssertEqual(list.selected, 1)
        XCTAssertTrue(list.navigate(.char("j"), count: 30))
        XCTAssertEqual(list.selected, 2)
        XCTAssertTrue(list.navigate(.char("k"), count: 30))
        XCTAssertEqual(list.selected, 1)
        XCTAssertTrue(list.navigate(.pageDown, count: 30))
        XCTAssertEqual(list.selected, 1 + ListState.pageStep)
        XCTAssertTrue(list.navigate(.end, count: 30))
        XCTAssertEqual(list.selected, 29)
        XCTAssertTrue(list.navigate(.pageDown, count: 30))
        XCTAssertEqual(list.selected, 29, "a page stops at the end")
        XCTAssertTrue(list.navigate(.pageUp, count: 30))
        XCTAssertEqual(list.selected, 29 - ListState.pageStep)
        XCTAssertTrue(list.navigate(.home, count: 30))
        XCTAssertEqual(list.selected, 0)
        XCTAssertTrue(list.navigate(.up, count: 30))
        XCTAssertEqual(list.selected, 29, "a single step wraps round")
        XCTAssertFalse(list.navigate(.enter, count: 30))
    }

    /// A Russian layout gives j and k as other letters: the keys, not the letters, move.
    func testTheLettersMoveOnAnyLayout() {
        var list = ListState()
        XCTAssertTrue(list.navigate(.char("о"), count: 5))
        XCTAssertEqual(list.selected, 1)
        XCTAssertTrue(list.navigate(.char("л"), count: 5))
        XCTAssertEqual(list.selected, 0)
    }

    /// A list that takes letters as typed text leaves them to the text.
    func testATypedListLeavesTheLettersAlone() {
        var list = ListState()
        XCTAssertFalse(list.navigate(.char("j"), count: 5, letters: false))
        XCTAssertFalse(list.navigate(.char("о"), count: 5, letters: false))
        XCTAssertEqual(list.selected, 0)
        XCTAssertTrue(list.navigate(.pageDown, count: 5, letters: false))
        XCTAssertEqual(list.selected, 4)
    }
}
