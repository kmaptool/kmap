import XCTest

@testable import kmap

/// Typing filters, spaces included. Enter toggles, and so does a space with an empty filter.
@MainActor
final class HideScreenTests: XCTestCase {
    func testASpaceInTheFilterHidesNothing() async {
        let ctx = AppContext()
        var hidden: Set<String> = []
        let screen = HideScreen(hidden: []) { hidden = $0 }
        for character in "bus stop" { _ = screen.handle(.char(character), ctx: ctx) }
        XCTAssertTrue(hidden.isEmpty)
        _ = screen.handle(.enter, ctx: ctx)
        XCTAssertEqual(hidden.count, 1, "Enter toggles what the filter shows")
    }

    /// A page does not wrap round at the ends.
    func testAPageStopsAtTheEnds() async {
        let ctx = AppContext()
        var hidden: Set<String> = []
        let screen = HideScreen(hidden: []) { hidden = $0 }
        _ = screen.handle(.end, ctx: ctx)
        _ = screen.handle(.enter, ctx: ctx)
        let last = hidden
        _ = screen.handle(.pageDown, ctx: ctx)
        _ = screen.handle(.enter, ctx: ctx)
        XCTAssertTrue(hidden.isEmpty, "the same last row, toggled back")
        _ = screen.handle(.home, ctx: ctx)
        _ = screen.handle(.enter, ctx: ctx)
        XCTAssertNotEqual(hidden, last)
        _ = screen.handle(.pageUp, ctx: ctx)
        _ = screen.handle(.enter, ctx: ctx)
        XCTAssertTrue(hidden.isEmpty, "the same first row, toggled back")
        _ = screen.handle(.pageDown, ctx: ctx)
        _ = screen.handle(.enter, ctx: ctx)
        XCTAssertEqual(hidden.count, 1, "a page down lands on a feature")
    }

    /// Not on the heading above it, and not on the 2nd one after a filter.
    func testTheCursorStartsOnTheFirstFeature() async {
        let ctx = AppContext(), screen = HideScreen(hidden: []) { _ in }
        XCTAssertEqual(screen.filter.list.selected, 1)
        for key: KeyEvent in [.char("b"), .esc] {
            _ = screen.handle(key, ctx: ctx)
            XCTAssertEqual(screen.filter.list.selected, 1)
        }
    }

    func testTheHeadingOverTheFirstFeatureIsShown() async throws {
        let ctx = AppContext(), screen = HideScreen(hidden: []) { _ in }, surface = Surface()
        func heading() throws -> Bool {
            surface.resize(100, 14)
            surface.clear(ctx.theme.base)
            screen.render(into: surface, rect: Rect(x: 0, y: 0, w: 100, h: 14), ctx: ctx)
            guard case .heading(let category) = try XCTUnwrap(screen.rows.first) else { return false }
            return surface.asText().contains(HideableNames.category(category).uppercased())
        }
        XCTAssertTrue(try heading())
        for _ in 0..<30 { _ = screen.handle(.down, ctx: ctx) }
        XCTAssertFalse(try heading())
        _ = screen.handle(.home, ctx: ctx)
        XCTAssertTrue(try heading())
        for _ in 0..<30 { _ = screen.handle(.down, ctx: ctx) }
        XCTAssertFalse(try heading())
        for _ in 0..<30 { _ = screen.handle(.up, ctx: ctx) }
        XCTAssertTrue(try heading())
    }

    func testShowAllIsOfTheFilter() async {
        let ctx = AppContext(), all = Set(HideableFeatures.all.map(\.id))
        let screen = HideScreen(hidden: all.union(["of a newer kmap"])) { _ in }
        for character in "bus stop" { _ = screen.handle(.char(character), ctx: ctx) }
        let shown = screen.rows.count { $0.feature != nil }
        _ = screen.handle(.ctrl("n"), ctx: ctx)
        XCTAssertEqual(screen.hidden.count, all.count + 1 - shown)
        _ = screen.handle(.esc, ctx: ctx)
        _ = screen.handle(.ctrl("n"), ctx: ctx)
        XCTAssertEqual(screen.hidden, [])
    }
}
