import XCTest

@testable import kmap

/// Typing filters, spaces included; only Enter, or space with nothing typed, toggles.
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

    /// A page stops at the ends, as in every list, rather than wrapping round.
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
}
