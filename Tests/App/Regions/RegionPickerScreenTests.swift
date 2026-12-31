import XCTest

@testable import kmap

/// The search of the region picker: with a kept query, the regions found can be marked in turn and
/// built together.
@MainActor
final class RegionPickerScreenTests: XCTestCase {
    private func context() throws -> AppContext {
        func feature(_ id: String, _ name: String, parent: String? = nil) -> [String: Any] {
            var properties: [String: Any] = [
                "id": id, "name": name,
                "urls": ["pbf": "https://x/\(id).osm.pbf"]
            ]
            if let parent { properties["parent"] = parent }
            return ["properties": properties]
        }
        let data = try JSONSerialization.data(withJSONObject: [
            "features": [
                feature("asia", "Asia"),
                feature("asia/nepal", "Nepal", parent: "asia"),
                feature("asia/india", "India", parent: "asia"),
                feature("asia/indonesia", "Indonesia", parent: "asia"),
                feature("europe", "Europe"),
                feature("europe/spain", "Spain", parent: "europe")
            ]
        ])
        let index = RegionIndex()
        try index.parse(data)
        return AppContext(index: index)
    }

    private func type(_ text: String, into screen: Screen, _ ctx: AppContext) {
        for c in text { _ = screen.handle(.char(c), ctx: ctx) }
    }

    private func labels(_ screen: Screen) -> [String] { screen.page.keys.map(\.label) }

    func testAKeptSearchCanBeMarkedAndAnotherSearchedFor() async throws {
        let ctx = try context()
        let screen = RegionPickerScreen()

        _ = screen.handle(.char("/"), ctx: ctx)
        type("nep", into: screen, ctx)
        XCTAssertEqual(labels(screen), [t("keep"), t("clear")])
        _ = screen.handle(.enter, ctx: ctx)
        XCTAssertEqual(screen.page.subject, t("search"), "the query stays applied")
        XCTAssertTrue(labels(screen).contains(t("mark several")))

        _ = screen.handle(.char(" "), ctx: ctx)
        XCTAssertTrue(labels(screen).contains(t("build %d", 1)), "Nepal is marked")

        // A new search opens with the old query, and Esc clears it.
        _ = screen.handle(.char("/"), ctx: ctx)
        _ = screen.handle(.esc, ctx: ctx)
        _ = screen.handle(.char("/"), ctx: ctx)
        type("ind", into: screen, ctx)
        _ = screen.handle(.enter, ctx: ctx)
        let found = ctx.regions.index.search("ind")
        let india = try XCTUnwrap(found.firstIndex { $0.id == "asia/india" })
        for _ in 0..<india { _ = screen.handle(.down, ctx: ctx) }
        _ = screen.handle(.char(" "), ctx: ctx)
        XCTAssertTrue(labels(screen).contains(t("build %d", 2)), "\(labels(screen))")

        guard case .push(let next) = screen.handle(.enter, ctx: ctx) else {
            return XCTFail("the marked regions did not open a recipe")
        }
        XCTAssertTrue(next is RecipeScreen)
    }

    func testEscapeClearsAKeptQueryBeforeItLeavesTheScreen() async throws {
        let ctx = try context()
        let screen = RegionPickerScreen()
        _ = screen.handle(.char("/"), ctx: ctx)
        type("nep", into: screen, ctx)
        _ = screen.handle(.enter, ctx: ctx)
        XCTAssertEqual(screen.page.subject, t("search"))
        guard case .none = screen.handle(.esc, ctx: ctx) else { return XCTFail("left early") }
        XCTAssertNil(screen.page.subject, "the tree is back")
        guard case .pop = screen.handle(.esc, ctx: ctx) else { return XCTFail("did not leave") }
    }

    func testOpeningAFoundRegionDropsTheQuery() async throws {
        let ctx = try context()
        let screen = RegionPickerScreen()
        _ = screen.handle(.char("/"), ctx: ctx)
        type("asia", into: screen, ctx)
        _ = screen.handle(.enter, ctx: ctx)
        _ = screen.handle(.right, ctx: ctx)
        XCTAssertNil(screen.page.subject, "inside Asia the list is its children")
    }

    /// The footer has Esc at the top, and Left inside a region.
    func testTheFooterNamesTheWayBack() async throws {
        let ctx = try context()
        let screen = RegionPickerScreen()
        screen.tick(ctx)
        XCTAssertTrue(screen.page.keys.map(\.key).contains("esc"))
        XCTAssertFalse(screen.page.keys.map(\.key).contains("←"))
        _ = screen.handle(.right, ctx: ctx)
        XCTAssertTrue(screen.page.keys.map(\.key).contains("←"))
    }

    /// To the row and the search that it was opened from.
    func testTheWayBackLeadsToTheSameRow() async throws {
        let ctx = try context(), screen = RegionPickerScreen()
        _ = screen.handle(.char("/"), ctx: ctx)
        type("a", into: screen, ctx)
        _ = screen.handle(.enter, ctx: ctx)
        let row = try XCTUnwrap(screen.visibleRegions(ctx.regions.index).firstIndex { $0.id == "asia" })
        for _ in 0..<row { _ = screen.handle(.down, ctx: ctx) }
        _ = screen.handle(.right, ctx: ctx)
        XCTAssertEqual(screen.currentID, "asia")
        _ = screen.handle(.down, ctx: ctx)
        _ = screen.handle(.left, ctx: ctx)
        XCTAssertNil(screen.currentID)
        XCTAssertEqual(screen.search.query, "a")
        XCTAssertEqual(screen.list.selected, row)

        _ = screen.handle(.esc, ctx: ctx)
        let europe = try XCTUnwrap(screen.visibleRegions(ctx.regions.index).firstIndex { $0.id == "europe" })
        XCTAssertGreaterThan(europe, 0)
        for _ in 0..<europe { _ = screen.handle(.down, ctx: ctx) }
        _ = screen.handle(.right, ctx: ctx)
        XCTAssertEqual(screen.currentID, "europe")
        _ = screen.handle(.esc, ctx: ctx)
        XCTAssertEqual(screen.list.selected, europe)
    }

    func testAMessageStaysInItsList() async throws {
        let ctx = try context(), screen = RegionPickerScreen()
        _ = screen.handle(.char("r"), ctx: ctx)
        XCTAssertNotNil(screen.message)
        _ = screen.handle(.right, ctx: ctx)
        XCTAssertNotNil(screen.currentID)
        XCTAssertNil(screen.message)
        for key in [KeyEvent.left, .char("/")] {
            _ = screen.handle(.char("r"), ctx: ctx)
            XCTAssertNotNil(screen.message)
            _ = screen.handle(key, ctx: ctx)
            XCTAssertNil(screen.message)
        }
    }

    /// The total of the basket is beside it.
    func testATypedSearchIsSeenOnANarrowTerminal() async throws {
        let ctx = try context(), screen = RegionPickerScreen(), surface = Surface()
        _ = screen.handle(.char(" "), ctx: ctx)
        _ = screen.handle(.char("/"), ctx: ctx)
        type("a long query", into: screen, ctx)
        surface.resize(22, 12)
        surface.clear(ctx.theme.base)
        screen.render(into: surface, rect: Rect(x: 0, y: 0, w: 22, h: 12), ctx: ctx)
        XCTAssertTrue(surface.asText().contains("…y" + drawnCursor), surface.asText())
    }

    /// The search and the row are those behind the build form.
    func testAFoundRegionIsStillSelectedAfterItsForm() async throws {
        let ctx = try context(), screen = RegionPickerScreen()
        _ = screen.handle(.char("/"), ctx: ctx)
        type("ind", into: screen, ctx)
        _ = screen.handle(.enter, ctx: ctx)
        let found = screen.visibleRegions(ctx.regions.index)
        let india = try XCTUnwrap(found.firstIndex { $0.id == "asia/india" })
        for _ in 0..<india { _ = screen.handle(.down, ctx: ctx) }
        guard case .push = screen.handle(.enter, ctx: ctx) else { return XCTFail("no form is opened") }
        XCTAssertEqual(screen.visibleRegions(ctx.regions.index)[safe: screen.list.selected]?.id, "asia/india")
    }
}
