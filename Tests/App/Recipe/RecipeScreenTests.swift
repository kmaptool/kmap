import XCTest

@testable import kmap

/// The profile row at the top of the build form: a chosen profile fills in the form and is
/// remembered, and a change on the form is not written back.
/// `@MainActor` because of the screens, and every test is `async` because the generated test list
/// on Linux cannot name a synchronous main-actor method.
@MainActor
final class RecipeScreenTests: XCTestCase {
    private var ctx: AppContext!

    override func setUp() {
        // On Linux `setUp` is nonisolated.
        MainActor.assumeIsolated {
            super.setUp()
            ctx = AppContext()
            let settings = ctx.settings
            let profiles = settings.settings.profiles
            let last = settings.settings.lastProfileID
            addTeardownBlock { @MainActor in
                settings.update {
                    $0.profiles = profiles; $0.lastProfileID = last
                }
            }

            // 2 profiles that differ in a visible row.
            var coarse = BuildChoices()
            coarse.contourInterval = 50
            var fine = BuildChoices()
            fine.contourInterval = 5
            settings.update {
                $0.profiles = [
                    BuildProfile(id: "coarse", name: "Coarse", choices: coarse),
                    BuildProfile(id: "fine", name: "Fine", choices: fine)
                ]
                $0.lastProfileID = "coarse"
            }
        }
    }

    /// Without an extract, so that nothing is probed.
    private var region: Region {
        Region(
            id: "continent/inland-region",
            name: "Inland Region",
            parentID: "continent",
            pbfURL: nil,
            bbox: BBox(minLon: 9, minLat: 46, maxLon: 17, maxLat: 49),
            boxes: []
        )
    }

    /// Without the seam patch by default. Only the overlap rows depend on it.
    private func screen(hasSeamPatch: Bool = false) -> RecipeScreen {
        RecipeScreen(regions: [region], settings: ctx.settings, hasSeamPatch: hasSeamPatch)
    }

    @discardableResult
    private func drawn(_ screen: Screen) -> String {
        let surface = Surface()
        surface.resize(140, 44)
        surface.clear(ctx.theme.base)
        screen.tick(ctx)
        let rect = Rect(x: 2, y: 2, w: 136, h: 40)
        screen.render(into: surface, rect: rect, ctx: ctx)
        // An open list is an overlay.
        screen.renderOverlay(into: surface, rect: rect, ctx: ctx)
        return surface.compose()
    }

    func testTheOverlapRowsFollowTheSeamPatch() async {
        XCTAssertFalse(
            drawn(screen()).contains("Land overlap"),
            "a stock mkgmap cannot draw past a frame, so the row would be a"
                + " promise the build cannot keep"
        )
        let patched = drawn(screen(hasSeamPatch: true))
        XCTAssertTrue(patched.contains("Tile overlap"), "with the patch both rows are on offer")
        XCTAssertTrue(patched.contains("Land overlap"))
        XCTAssertTrue(patched.contains("2048"), "the tile overlap says its own figure")
        XCTAssertTrue(patched.contains("640"), "and the land its own")
    }

    /// The elevation download cost on the form. It is measured on the server, so offline there is
    /// only a note.
    func testThePanelSaysWhatTheElevationWillCost() async {
        let frame = drawn(screen())
        XCTAssertTrue(
            frame.lowercased().contains("elevation"),
            "the block has to be there when a build takes elevation at all"
        )
        XCTAssertTrue(
            frame.contains("costs to fetch") || frame.contains("to download")
                || frame.contains("cell"),
            "and say either the figure or that it is being worked out"
        )
    }

    func testTheFormOpensOnTheProfileAndSaysWhichOne() async {
        let screen = self.screen()
        let frame = drawn(screen)
        XCTAssertTrue(frame.contains("Coarse"), "the profile in use has to be on the form")
        XCTAssertTrue(frame.contains("50 m"), "and the form has to be filled in from it")
    }

    func testChoosingAnotherProfileFillsTheFormInFromItAndIsRemembered() async {
        let screen = self.screen()
        drawn(screen)

        // The profile row is the first one.
        _ = screen.handle(.right, ctx: ctx)
        let frame = drawn(screen)
        XCTAssertTrue(frame.contains("Fine"))
        XCTAssertTrue(frame.contains("5 m"), "changing the profile changes the choices")
        XCTAssertFalse(frame.contains("50 m"))

        // In memory and on disk.
        XCTAssertEqual(ProfileStore(ctx.settings).current.id, "fine")
        XCTAssertEqual(ProfileStore(SettingsStore()).current.id, "fine")
    }

    func testAChangeOnTheFormIsSaidOutLoudAndNotWrittenDown() async {
        let screen = self.screen()
        drawn(screen)

        // Down to Contour lines, then Interval, and a value other than that of the profile.
        _ = screen.handle(.down, ctx: ctx)
        _ = screen.handle(.down, ctx: ctx)
        _ = screen.handle(.down, ctx: ctx)
        _ = screen.handle(.right, ctx: ctx)

        let frame = drawn(screen)
        XCTAssertFalse(frame.contains("50 m"), "the interval should have moved")
        XCTAssertTrue(frame.contains("changed for this map only"), "a form moved off its profile has to say so")

        // The profile is unchanged, before and after leaving.
        XCTAssertEqual(ProfileStore(ctx.settings).profile("coarse")?.choices.contourInterval, 50)
        _ = screen.handle(.esc, ctx: ctx)
        XCTAssertEqual(ProfileStore(ctx.settings).profile("coarse")?.choices.contourInterval, 50)

        // The next map opens on the profile.
        let again = self.screen()
        XCTAssertTrue(drawn(again).contains("50 m"))
    }

    func testTheProfileRowOpensTheListOfThemInTheOrderTheyAreOffered() async {
        let screen = self.screen()
        drawn(screen)
        _ = screen.handle(.enter, ctx: ctx)
        XCTAssertTrue(
            screen.footerHints.map(\.label) == Widgets.optionListHints.map(\.label),
            "⏎ on the profile row should open the list"
        )
        let frame = drawn(screen)
        XCTAssertTrue(frame.contains("Coarse") && frame.contains("Fine"))
    }

    /// An arrow on the profile row keeps the changes of the map. The list drops them.
    func testAnArrowOnTheProfileRowKeepsTheMapsChanges() async {
        let screen = self.screen()
        drawn(screen)
        for _ in 0..<3 { _ = screen.handle(.down, ctx: ctx) }
        _ = screen.handle(.right, ctx: ctx)
        for _ in 0..<3 { _ = screen.handle(.up, ctx: ctx) }
        _ = screen.handle(.right, ctx: ctx)
        let frame = drawn(screen)
        XCTAssertFalse(frame.contains("50 m"), "the interval stays as changed")
        XCTAssertTrue(frame.contains("changed for this map only"))
    }

    /// The same profile chosen in the list resets the form.
    func testPickingTheProfileAgainDropsTheMapsChanges() async {
        let screen = self.screen()
        drawn(screen)
        for _ in 0..<3 { _ = screen.handle(.down, ctx: ctx) }
        _ = screen.handle(.right, ctx: ctx)
        for _ in 0..<3 { _ = screen.handle(.up, ctx: ctx) }
        _ = screen.handle(.enter, ctx: ctx)
        _ = screen.handle(.enter, ctx: ctx)
        let frame = drawn(screen)
        XCTAssertTrue(frame.contains("50 m"))
        XCTAssertFalse(frame.contains("changed for this map only"))
    }

    /// The form has the chosen profile, the settings still the old one.
    func testARefusedSaveOfTheChosenProfileIsSaid() async throws {
        let screen = screen()
        let file = Paths.settingsFile, kept = try? Data(contentsOf: file)
        FileTools.removeIfPresent(file)
        try FileManager.default.createDirectory(at: file, withIntermediateDirectories: true)
        defer {
            FileTools.removeIfPresent(file)
            if let kept { try? FileTools.write(kept, to: file) }
        }
        screen.form.list.selected = 0
        _ = screen.handle(.right, ctx: ctx)
        XCTAssertEqual(screen.form.currentProfileID, "fine")
        XCTAssertNotNil(screen.form.message)
    }

    /// The list of the form is from this copy of the settings.
    func testAProfileDeletedByAnotherKmapIsSaidToBeGone() async throws {
        let screen = screen()
        XCTAssertTrue(ProfileStore(SettingsStore()).delete("fine"))
        screen.form.list.selected = 0
        _ = screen.handle(.right, ctx: ctx)
        XCTAssertEqual(screen.form.message, t("%@ is already gone — another kmap deleted it", "Fine"))
        XCTAssertEqual(ctx.settings.settings.lastProfileID, "coarse")
        XCTAssertEqual(screen.form.currentProfileID, "coarse")
        XCTAssertEqual(screen.form.recipe.contourInterval, 50, "not that of the deleted one")
    }

    /// The list of the form is of the last frame.
    func testAProfileChangedByAnotherKmapIsTakenAsItIsNow() async throws {
        let screen = screen()
        _ = ProfileStore(SettingsStore()).change("fine") { profile, _ in profile.choices.contourInterval = 25 }
        screen.form.list.selected = 0
        _ = screen.handle(.right, ctx: ctx)
        XCTAssertEqual(screen.form.currentProfileID, "fine")
        XCTAssertEqual(screen.form.recipe.contourInterval, 25)
        screen.tick(ctx)
        XCTAssertFalse(screen.form.isModified)
    }

    func testARegionWithoutAnExtractIsNotBuilt() async {
        let screen = screen()
        drawn(screen)
        screen.form.list.selected = screen.form.fields.count - 1
        XCTAssertEqual(screen.form.selectedField, .build)
        if case .none = screen.handle(.enter, ctx: ctx) {} else { XCTFail("a build of nothing") }
        XCTAssertEqual(screen.form.message, t("this region has no downloadable extract"))
    }
}
