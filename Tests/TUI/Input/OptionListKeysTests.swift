import XCTest

@testable import kmap

/// Every drop-down list takes the same keys.
final class OptionListKeysTests: XCTestCase {
    private func take(_ key: KeyEvent, at: Int = 2, count: Int = 30) -> (OptionListKeys.Action?, Int) {
        var at = at
        let action = OptionListKeys.take(key, at: &at, count: count)
        return (action, at)
    }

    func testAListMovesAsAnyListDoes() {
        XCTAssertEqual(take(.down).1, 3)
        XCTAssertEqual(take(.char("k")).1, 1)
        XCTAssertEqual(take(.char("о")).1, 3, "j on a Russian layout")
        XCTAssertEqual(take(.tab).1, 3)
        XCTAssertEqual(take(.pageDown).1, 2 + ListState.pageStep)
        XCTAssertEqual(take(.end).1, 29)
        XCTAssertEqual(take(.home).1, 0)
        XCTAssertEqual(take(.up, at: 0).1, 29, "a single step wraps round")
        XCTAssertEqual(take(.down).0, .moved)
    }

    func testEnterOrSpaceChoosesAndEscLeftOrHCloses() {
        for key: KeyEvent in [.enter, .char(" ")] { XCTAssertEqual(take(key).0, .choose) }
        for key: KeyEvent in [.esc, .left, .char("h"), .char("р")] { XCTAssertEqual(take(key).0, .close) }
        XCTAssertEqual(take(.enter).1, 2, "only a move moves")
        XCTAssertEqual(take(.ctrl("c")).0, .quit)
        XCTAssertNil(take(.char("x")).0)
    }
}
