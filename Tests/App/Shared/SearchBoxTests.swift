import XCTest

@testable import kmap

final class SearchBoxTests: XCTestCase {
    private func row(_ draw: (Surface, Rect, Theme) -> Void) -> String {
        let surface = Surface()
        surface.resize(24, 3)
        draw(surface, Rect(x: 0, y: 0, w: 24, h: 3), Theme())
        return surface.asText().split(separator: "\n").first.map(String.init) ?? ""
    }

    /// Open, it shows its end with the cursor; closed, its start.
    func testALongQueryLeavesRoomForTheNote() {
        var box = SearchBox()
        box.query = "a query of many words"
        for (isOpen, end) in [(true, "words\(drawnCursor) 5 of 9"), (false, "… 5 of 9")] {
            box.open = isOpen
            let shown = row { box.draw(into: $0, rect: $1, trailing: "5 of 9", trailingStyle: $2.base, theme: $2) }
            XCTAssertTrue(shown.hasSuffix(end), shown)
        }
    }

    /// As at the end of a copied line.
    func testAPastedLineBreakIsNotTyped() {
        var box = SearchBox(query: "Open", open: true), list = ListState()
        list.selected = 3
        _ = box.take(.char("T"), list: &list)
        XCTAssertEqual(list.selected, 0)
        _ = box.take(.paste("opo\n"), list: &list)
        XCTAssertEqual(box.query, "OpenTopo")
        list.selected = 3
        _ = box.take(.enter, list: &list)
        XCTAssertFalse(box.open)
        XCTAssertEqual(list.selected, 3)
    }
}
