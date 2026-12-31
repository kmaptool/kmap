import XCTest

@testable import kmap

final class TypedFilterTests: XCTestCase {
    private func row(_ draw: (Surface, Rect, Theme) -> Void) -> String {
        let surface = Surface()
        surface.resize(24, 3)
        draw(surface, Rect(x: 0, y: 0, w: 24, h: 3), Theme())
        return surface.asText().split(separator: "\n").first.map(String.init) ?? ""
    }

    /// Backspace in an empty filter changes nothing.
    func testAChangedFilterStartsTheListFromTheTop() {
        var filter = TypedFilter()
        filter.list.selected = 3
        XCTAssertTrue(filter.take(.backspace, count: 9))
        XCTAssertEqual(filter.list.selected, 3)
        XCTAssertTrue(filter.take(.char("a"), count: 9))
        XCTAssertEqual(filter.list.selected, 0)
        XCTAssertFalse(filter.take(.enter, count: 9))
    }

    func testALongFilterLeavesRoomForTheNote() {
        var filter = TypedFilter()
        filter.query = "a query of many words"
        let shown = row {
            _ = filter.drawHeader(into: $0, trailing: "5 of 9", trailingStyle: $2.base, rect: $1, y: 0, theme: $2)
        }
        XCTAssertTrue(shown.hasSuffix("words\(drawnCursor) 5 of 9"), shown)
    }
}
