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
            if let form = form(), !form.styleChoices.isEmpty { return }
            Thread.sleep(forTimeInterval: 0.01)
        }
    }

    private func form(for profile: BuildProfile) -> RecipeForm {
        var recipe = BuildRecipe(
            region: Region(id: "x", name: "X", parentID: nil, pbfURL: nil, bbox: .empty, boxes: []),
            style: .standIn,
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
        _ = screen.handle(.esc, ctx: ctx)
        XCTAssertEqual(ProfileStore(ctx.settings).profile(alps.id)?.choices.zoomPlanID, mine.id)
    }

    func testAMissingStyleIsSaidAndKept() async throws {
        var choices = BuildChoices()
        choices.styleID = "typ:gone-away"
        let alps = profile(choices)

        let form = form(for: alps)
        XCTAssertEqual(form.missingStyleID, "typ:gone-away")
        XCTAssertTrue(form.value(for: .style).contains("typ:gone-away"))

        let screen = ProfileEditScreen(profile: alps, settings: ctx.settings, hasSeamPatch: false)
        screen.tick(ctx)
        _ = screen.handle(.esc, ctx: ctx)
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
        XCTAssertTrue(stays(.esc))
        XCTAssertTrue(stays(.ctrl("c")), "another key asks again")
        _ = screen.handle(.down, ctx: ctx)
        XCTAssertTrue(stays(.ctrl("c")), "not straight after its refusal")
        if case .quit = screen.handle(.ctrl("c"), ctx: ctx) {} else { XCTFail("the same key again leaves") }
    }
}
