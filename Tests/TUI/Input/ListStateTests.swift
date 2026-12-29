import XCTest

@testable import kmap

/// Moving through a list: the keys, the selection and the rows on screen.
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

    // Which row is selected and which rows are on screen are separate questions; the selection
    // must stay inside the window.

    func testMovingWrapsRoundTheEndsBecauseTheFarEndIsWhatYouAreReachingFor() {
        var list = ListState()
        list.move(-1, count: 10)
        XCTAssertEqual(list.selected, 9)
        list.move(1, count: 10)
        XCTAssertEqual(list.selected, 0)
        list.move(3, count: 10)
        XCTAssertEqual(list.selected, 3)
    }

    func testAPageJumpStopsAtTheEndRatherThanWrappingPastIt() {
        var list = ListState()
        list.jump(to: 2, count: 100)
        list.move(-20, count: 100, wrap: false)
        XCTAssertEqual(list.selected, 0)
        list.move(200, count: 100, wrap: false)
        XCTAssertEqual(list.selected, 99)
    }

    func testAnEmptyListSelectsNothingRatherThanRowMinusOne() {
        // A search with no hits, or a region with no children.
        var list = ListState()
        list.jump(to: 5, count: 10)
        list.move(0, count: 0)
        XCTAssertEqual(list.selected, 0)
        XCTAssertEqual(list.offset, 0)
        list.jump(to: 3, count: 0)
        XCTAssertEqual(list.selected, 0)
        list.clamp(count: 0, visible: 10)
        XCTAssertEqual(list.offset, 0)
    }

    func testJumpingIsHeldInsideTheList() {
        var list = ListState()
        list.jump(to: 999, count: 10)
        XCTAssertEqual(list.selected, 9)
        list.jump(to: -5, count: 10)
        XCTAssertEqual(list.selected, 0)
    }

    func testTheWindowFollowsTheSelectionDownAndBackUp() {
        var list = ListState()
        list.jump(to: 20, count: 100)
        list.clamp(count: 100, visible: 10)
        XCTAssertEqual(list.offset, 11)  // the selected row is the last shown
        XCTAssertTrue((list.offset..<(list.offset + 10)).contains(list.selected))
        list.jump(to: 5, count: 100)
        list.clamp(count: 100, visible: 10)
        XCTAssertEqual(list.offset, 5)
    }

    func testTheWindowNeverShowsPastTheEndOfTheList() {
        // Otherwise the last screenful is drawn half empty.
        var list = ListState()
        list.jump(to: 99, count: 100)
        list.clamp(count: 100, visible: 10)
        XCTAssertEqual(list.offset, 90)
        XCTAssertEqual(list.offset + 10, 100)
    }

    func testAListShorterThanTheWindowStartsAtTheTop() {
        var list = ListState()
        list.jump(to: 2, count: 3)
        list.clamp(count: 3, visible: 20)
        XCTAssertEqual(list.offset, 0)
    }

    func testAListThatShrankUnderTheSelectionIsPulledBackIn() {
        // Typing into the search box narrows the list while a far row is selected.
        var list = ListState()
        list.jump(to: 90, count: 100)
        list.clamp(count: 100, visible: 10)
        list.clamp(count: 4, visible: 10)
        XCTAssertEqual(list.selected, 3)
        XCTAssertEqual(list.offset, 0)
    }

    func testWalkingTheWholeListKeepsTheSelectionOnScreenAtEveryStep() {
        var list = ListState()
        for _ in 0..<250 {
            list.move(1, count: 200)
            list.clamp(count: 200, visible: 12)
            XCTAssertTrue(
                (list.offset..<(list.offset + 12)).contains(list.selected),
                "selected \(list.selected) outside \(list.offset)…"
            )
            XCTAssertLessThanOrEqual(list.offset + 12, 200)
        }
    }
}
