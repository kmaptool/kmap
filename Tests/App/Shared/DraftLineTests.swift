import XCTest

@testable import kmap

final class DraftLineTests: XCTestCase {
    func testALongDraftShowsItsEndAndTheCursor() {
        XCTAssertEqual(DraftLine.value("/tmp/maps", width: 10), "/tmp/maps▏")
        XCTAssertEqual(DraftLine.value("/tmp/maps", width: 9), "…mp/maps▏")
        XCTAssertEqual(DraftLine.value("", width: 5), "▏")
        XCTAssertEqual(DraftLine.value("", width: 0), "▏")
    }

    /// A wide character takes 2 cells and is not cut in half.
    func testTheWidthIsInCells() {
        let shown = DraftLine.value("ab山川", width: 5)
        XCTAssertEqual(shown, "…川▏")
        XCTAssertLessThanOrEqual(Text.cellWidth(shown), 5)
    }

    /// The row has other text under it.
    func testTheLineFitsItsPlaceAndClearsIt() {
        let surface = Surface(), theme = Theme()
        surface.resize(20, 1)
        surface.text(0, 0, String(repeating: "x", count: 20), theme.base)
        let rect = Rect(x: 1, y: 0, w: 16, h: 1)
        let end = DraftLine.draw(surface, "name: ", draft: "a", rect: rect, labelStyle: theme.base, theme: theme)
        XCTAssertEqual(end, 8)
        XCTAssertEqual(surface.asText(), "xname: a\(drawnCursor)        xxx")
        DraftLine.draw(surface, "name: ", draft: "a long name", rect: rect, labelStyle: theme.base, theme: theme)
        XCTAssertEqual(surface.asText(), "xname: …ong name\(drawnCursor)xxx")
    }
}
