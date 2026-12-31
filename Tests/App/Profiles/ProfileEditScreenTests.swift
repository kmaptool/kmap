import XCTest

@testable import kmap

@MainActor
final class ProfileEditScreenTests: XCTestCase {
    private var ctx: AppContext!
    private var made: [String] = []

    override func setUp() async throws {
        ctx = AppContext()
    }

    override func tearDown() async throws {
        for id in made { _ = ProfileStore(ctx.settings).delete(id) }
    }

    private func profile(_ choices: BuildChoices) -> BuildProfile {
        let profile = ProfileStore(ctx.settings).add(named: "edit-\(UUID().uuidString.prefix(8))", choices: choices)
        made.append(profile.id)
        return profile
    }

    private func scanned(_ tick: () -> Void, _ form: () -> RecipeForm?) {
        for _ in 0..<500 {
            tick()
            if let form = form(), !form.styles.all.isEmpty { return }
            Thread.sleep(forTimeInterval: 0.01)
        }
    }

    private func form(for profile: BuildProfile) -> RecipeForm {
        var recipe = BuildRecipe(
            region: Region(id: "x", name: "X", parentID: nil, pbfURL: nil, bbox: .empty, boxes: []),
            style: .placeholder,
            outputDirectory: FileManager.default.temporaryDirectory
        )
        RecipeChoices.apply(
            profile.choices,
            to: &recipe,
            style: nil,
            regionCodePage: 1252,
            plans: ZoomPlanStore(ctx.settings).all
        )
        let form = RecipeForm(mode: .build, recipe: recipe, regionCodePage: 1252, askedStyleID: profile.choices.styleID)
        form.profiles = ProfileStore(ctx.settings).all
        form.currentProfileID = profile.id
        scanned({ form.tick(ctx) }, { form })
        return form
    }

    func testAProfilesOwnZoomPlanIsKept() async throws {
        let mine = ZoomPlanStore(ctx.settings).copy(ZoomPlan.builtins[0], named: "kept plan")
        defer { _ = ZoomPlanStore(ctx.settings).delete(mine.id) }
        var choices = BuildChoices()
        choices.levelsID = mine.levelsID
        choices.zoomPlanID = mine.id
        let alps = profile(choices)

        let form = form(for: alps)
        XCTAssertEqual(form.recipe.zoomPlan.id, mine.id)
        XCTAssertFalse(form.isModified)

        let screen = ProfileEditScreen(profile: alps, settings: ctx.settings, hasSeamPatch: false)
        screen.tick(ctx)
        for key: KeyEvent in [.down, .right, .esc] { _ = screen.handle(key, ctx: ctx) }
        let saved = ProfileStore(ctx.settings).profile(alps.id)
        XCTAssertNotEqual(saved?.choices, choices, "another row is changed")
        XCTAssertEqual(saved?.choices.zoomPlanID, mine.id)
    }

    func testAMissingStyleIsSaidAndKept() async throws {
        var choices = BuildChoices()
        choices.styleID = "typ:gone-away"
        let alps = profile(choices)

        let form = form(for: alps)
        XCTAssertEqual(form.styles.missingID, "typ:gone-away")
        XCTAssertTrue(RecipeFormFixture.text(.style, in: form).contains("typ:gone-away"))

        let screen = ProfileEditScreen(profile: alps, settings: ctx.settings, hasSeamPatch: false)
        screen.tick(ctx)
        for key: KeyEvent in [.down, .down, .right, .esc] { _ = screen.handle(key, ctx: ctx) }
        XCTAssertNotEqual(ProfileStore(ctx.settings).profile(alps.id)?.choices, choices, "another row is changed")
        XCTAssertEqual(ProfileStore(ctx.settings).profile(alps.id)?.choices.styleID, "typ:gone-away")
    }

    func testQuittingFromAnOpenListSavesTheProfile() async throws {
        let alps = profile(BuildChoices())
        let screen = ProfileEditScreen(profile: alps, settings: ctx.settings, hasSeamPatch: false)
        screen.tick(ctx)
        for _ in 0..<10 { _ = screen.handle(.down, ctx: ctx) }
        _ = screen.handle(.right, ctx: ctx)
        _ = screen.handle(.up, ctx: ctx)
        _ = screen.handle(.up, ctx: ctx)
        _ = screen.handle(.enter, ctx: ctx)
        XCTAssertEqual(screen.footerHints.map(\.key), Widgets.optionListHints.map(\.key), "a list is open")
        if case .quit = screen.handle(.ctrl("c"), ctx: ctx) {} else { XCTFail("^C quits") }
        XCTAssertEqual(ProfileStore(ctx.settings).profile(alps.id)?.choices.routable, false, "the change was saved")
    }

    /// Only the same key again, at once, leaves.
    func testARefusedSaveLeavesOnlyOnTheSameKeyAgain() async throws {
        let alps = profile(BuildChoices())
        let screen = ProfileEditScreen(profile: alps, settings: ctx.settings, hasSeamPatch: false)
        screen.tick(ctx)
        let file = Paths.settingsFile
        let kept = try? Data(contentsOf: file)
        FileTools.removeIfPresent(file)
        try FileManager.default.createDirectory(at: file, withIntermediateDirectories: true)
        defer {
            FileTools.removeIfPresent(file)
            if let kept { try? FileTools.write(kept, to: file) }
        }

        func stays(_ key: KeyEvent) -> Bool {
            if case .none = screen.handle(key, ctx: ctx) { return true }
            return false
        }
        // Contours, a change to save.
        _ = screen.handle(.down, ctx: ctx)
        _ = screen.handle(.right, ctx: ctx)
        XCTAssertTrue(stays(.esc))
        XCTAssertTrue(stays(.ctrl("c")), "another key asks again")
        _ = screen.handle(.down, ctx: ctx)
        XCTAssertTrue(stays(.ctrl("c")), "not straight after its refusal")
        if case .quit = screen.handle(.ctrl("c"), ctx: ctx) {} else { XCTFail("the same key again leaves") }
    }

    func testNothingIsWrittenWithoutAnEdit() async throws {
        let alps = profile(BuildChoices()), elsewhere = ProfileStore(SettingsStore())
        let screen = ProfileEditScreen(profile: alps, settings: ctx.settings, hasSeamPatch: false)
        screen.tick(ctx)
        XCTAssertNotNil(elsewhere.change(alps.id) { now, _ in now.choices.contourInterval = 50 })
        if case .pop = screen.handle(.esc, ctx: ctx) {} else { XCTFail("Esc leaves") }
        XCTAssertEqual(ProfileStore(SettingsStore()).profile(alps.id)?.choices.contourInterval, 50)
        XCTAssertTrue(elsewhere.delete(alps.id))
        _ = screen.handle(.esc, ctx: ctx)
        XCTAssertNil(ProfileStore(SettingsStore()).profile(alps.id), "it is not brought back")
    }

    /// The refused change is in this run, but not in the file.
    func testAnEditorOpenedAfterARefusedSaveWritesTheChange() async throws {
        let alps = profile(BuildChoices())
        let screen = ProfileEditScreen(profile: alps, settings: ctx.settings, hasSeamPatch: false)
        screen.tick(ctx)
        for key: KeyEvent in [.down, .right] { _ = screen.handle(key, ctx: ctx) }
        try withoutSettingsFile {
            for _ in 0..<2 { _ = screen.handle(.esc, ctx: ctx) }
        }
        let kept = try XCTUnwrap(ProfileStore(ctx.settings).profile(alps.id))
        XCTAssertNotEqual(kept.choices, alps.choices)
        let again = ProfileEditScreen(profile: kept, settings: ctx.settings, hasSeamPatch: false)
        again.tick(ctx)
        if case .pop = again.handle(.esc, ctx: ctx) {} else { XCTFail("Esc leaves") }
        XCTAssertEqual(ProfileStore(SettingsStore()).profile(alps.id)?.choices, kept.choices)
    }

    /// The list of the styles is open over the editor.
    func testQuittingFromAnotherScreenSavesTheProfile() async throws {
        let alps = profile(BuildChoices())
        let screen = ProfileEditScreen(profile: alps, settings: ctx.settings, hasSeamPatch: false)
        screen.tick(ctx)
        for _ in 0..<10 { _ = screen.handle(.down, ctx: ctx) }
        _ = screen.handle(.right, ctx: ctx)
        var stack = ScreenStack(root: MainMenuScreen())
        stack.apply(.push(screen), ctx)
        stack.apply(.push(StylePickerScreen(styles: [], current: .placeholder) { _ in }), ctx)
        try withoutSettingsFile { stack.apply(.quit, ctx) }
        XCTAssertFalse(stack.hasQuit, "the change is not saved")
        XCTAssertTrue(stack.active === screen)
        stack.apply(.push(StylePickerScreen(styles: [], current: .placeholder) { _ in }), ctx)
        stack.apply(.quit, ctx)
        XCTAssertTrue(stack.hasQuit)
        XCTAssertEqual(ProfileStore(SettingsStore()).profile(alps.id)?.choices.routable, false)
    }

    /// The refused change is in this run, so it has to be undone there too.
    func testAnUndoneEditIsSavedAfterARefusal() async throws {
        let alps = profile(BuildChoices())
        let screen = ProfileEditScreen(profile: alps, settings: ctx.settings, hasSeamPatch: false)
        screen.tick(ctx)
        try withoutSettingsFile { for key: KeyEvent in [.down, .right, .esc] { _ = screen.handle(key, ctx: ctx) } }
        XCTAssertNotEqual(ProfileStore(ctx.settings).profile(alps.id)?.choices, alps.choices)
        for key: KeyEvent in [.right, .esc] { _ = screen.handle(key, ctx: ctx) }
        XCTAssertEqual(ProfileStore(ctx.settings).profile(alps.id)?.choices, alps.choices)
    }
}
