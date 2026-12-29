import XCTest

@testable import kmap

/// The panel beside the new-map form: the cost of the build, the output folder, the warnings and
/// the help for the current row.
final class RecipePanelTests: XCTestCase {
    private var ctx: AppContext!

    @MainActor
    override func setUp() async throws {
        ctx = AppContext()
    }

    private static let somewhere = Region(
        id: "large-region",
        name: "Large Inland Region",
        parentID: nil,
        pbfURL: nil,
        bbox: BBox(minLon: 32.15, minLat: 43.18, maxLon: 36.68, maxLat: 46.25),
        boxes: [],
        childIDs: []
    )

    @MainActor
    private func drawn(_ screen: RecipeScreen) -> String {
        let surface = Surface()
        surface.resize(120, 44)
        surface.clear(ctx.theme.base)
        screen.tick(ctx)
        screen.render(into: surface, rect: Rect(x: 2, y: 2, w: 116, h: 40), ctx: ctx)
        return surface.asText()
    }

    @MainActor
    private func screen() -> RecipeScreen {
        RecipeScreen(region: Self.somewhere, settings: ctx.settings, hasSeamPatch: true)
    }

    @MainActor
    func testThePanelSaysWhatTheFormCannot() async {
        let text = drawn(screen())
        for wanted in ["REGION", "COST", "OUTPUT FOLDER"] {
            XCTAssertTrue(text.contains(wanted), "the panel should still say \(wanted)")
        }
        XCTAssertTrue(text.contains("Large Inland Region"))
    }

    /// An unknown source in a profile is reported in place of the cost.
    @MainActor
    func testASourceKmapDoesNotHaveIsSaidInsteadOfTheCost() async {
        var choices = BuildChoices()
        choices.contours = true
        choices.demSources = "srtm1,view3"
        let profile = ProfileStore(ctx.settings).add(named: "old sources", choices: choices)
        let before = ctx.settings.settings.lastProfileID
        defer {
            ctx.settings.update {
                $0.profiles.removeAll { $0.id == profile.id }
                $0.lastProfileID = before
            }
        }
        ProfileStore(ctx.settings).use(profile.id)
        let text = drawn(screen())
        XCTAssertTrue(text.contains("no elevation source called srtm1"), text)
        XCTAssertFalse(text.contains("working out what this costs"), text)
    }

    /// The help on the panel is that of the row under the cursor.
    @MainActor
    func testTheExplanationFollowsTheCursor() async {
        let screen = self.screen()
        _ = drawn(screen)  // The rows exist only after a render.

        // The road-repair row.
        var found = false
        for _ in 0..<40 {
            if drawn(screen).contains("that is a dead end") { found = true; break }
            _ = screen.handle(.down, ctx: ctx)
        }
        XCTAssertTrue(found, "the road-repair row should explain itself")

        _ = screen.handle(.up, ctx: ctx)
        XCTAssertFalse(
            drawn(screen).contains("that is a dead end"),
            "an explanation for a row nobody is on is a screen nobody reads"
        )
    }

    /// Only a warning true for this map is shown.
    @MainActor
    func testAWarningAppearsOnlyWhenItApplies() async {
        let screen = self.screen()
        let text = drawn(screen)
        // The default code page has no Cyrillic, and the fixture is east of the meridian of the
        // warning.
        XCTAssertTrue(text.contains("1252"), "a western code page over Cyrillic ground is worth saying")
        XCTAssertTrue(text.contains("WORTH KNOWING"))
    }
}
