import XCTest

@testable import kmap

final class NoticeTests: XCTestCase {
    /// On a full screen there may be other text under it.
    func testTheMessageIsAloneInItsRow() {
        let surface = Surface(), theme = Theme()
        surface.resize(12, 2)
        surface.text(0, 0, String(repeating: "x", count: 12), theme.base)
        surface.text(0, 1, String(repeating: "x", count: 12), theme.base)
        var notice = Notice()
        notice.say("done")
        notice.draw(into: surface, rect: Rect(x: 1, y: 0, w: 10, h: 2), theme: theme)
        XCTAssertEqual(surface.asText().split(separator: "\n"), ["xxxxxxxxxxxx", "xdone      x"])
    }

    func testARefusalIsRed() {
        let surface = Surface(), theme = Theme()
        surface.resize(8, 1)
        var notice = Notice()
        for (isError, colour) in [(true, theme.danger), (false, theme.ok)] {
            notice.say("text", error: isError)
            notice.draw(into: surface, rect: Rect(x: 0, y: 0, w: 8, h: 1), theme: theme)
            XCTAssertEqual(surface.cell(0, 0)?.style.fg, colour)
        }
    }

    func testAMissingFileIsRefused() {
        var notice = Notice()
        XCTAssertFalse(notice.sayMissing(nil))
        XCTAssertNil(notice.text)
        XCTAssertTrue(notice.sayMissing(URL(fileURLWithPath: "/nowhere/a.txt")))
        XCTAssertTrue(notice.isError)
        XCTAssertEqual(notice.text?.contains("a.txt"), true)
    }

    func testAnErrorOfSeveralLinesIsOneRow() {
        var notice = Notice()
        notice.say("one\r\ntwo\nthree")
        XCTAssertEqual(notice.text, "one two three")
    }
}
