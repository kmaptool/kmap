import XCTest

@testable import kmap

@MainActor
final class RecipeFormTests: ScreenTestCase {
    private lazy var form = RecipeFormFixture.form(.build)

    private func select(_ field: RecipeField) throws {
        form.list.selected = try XCTUnwrap(form.fields.firstIndex(of: field))
    }

    private func press(_ keys: KeyEvent...) { for key in keys { _ = form.handle(key, ctx: ctx) } }

    private func drawn(width: Int) -> String {
        let surface = Surface(), rect = Rect(x: 0, y: 0, w: width, h: 60)
        surface.resize(width, 60)
        surface.clear(ctx.theme.base)
        RecipeFormView(form: form, ctx: ctx).draw(into: surface, rect: rect)
        return surface.asText()
    }

    /// The value returns with the row.
    func testARowThatDoesNotApplyKeepsItsValue() async throws {
        form.recipe.routable = false
        form.recipe.healRoadEnds = true
        XCTAssertTrue(form.isInert(.healRoads))
        try select(.healRoads)
        press(.right, .left, .right, .enter)
        XCTAssertNil(form.picker)
        XCTAssertTrue(form.recipe.healRoadEnds)
    }

    func testAMessageGoesWithTheTypedFolder() async throws {
        try select(.output)
        form.message = "said before"
        press(.enter)
        XCTAssertNotNil(form.entry)
        XCTAssertNil(form.message)
        form.message = "said before"
        press(.esc)
        XCTAssertNil(form.message)
    }

    func testTheEndOfALongFolderIsShown() async throws {
        try select(.output)
        press(.enter, .paste("/" + String(repeating: "long/", count: 40) + "end"))
        XCTAssertTrue(drawn(width: 80).contains("long/end" + drawnCursor))
    }

    /// The letter count is after it.
    func testTheCursorOfALongNameIsShownOnANarrowForm() async throws {
        try select(.productName)
        press(.enter)
        for _ in form.entry?.text ?? "" { press(.backspace) }
        press(.paste(String(repeating: "a", count: 25) + "end"))
        XCTAssertTrue(drawn(width: 46).contains("end\(drawnCursor)  28/"), drawn(width: 46))
    }

    /// The message has the reason of a refused build, which may be fixed by the change.
    func testAnyChangeClearsTheMessage() async throws {
        form.message = "refused"
        try select(.routable)
        press(.right)
        XCTAssertNil(form.message)

        form.message = "refused"
        try select(.demSource)
        form.recipe.demLayer = true
        press(.enter, .down)
        XCTAssertNotNil(form.message, "nothing chosen yet")
        press(.enter)
        XCTAssertNil(form.message)

        form.message = "refused"
        try select(.style)
        guard case .route(.push(let styles)) = form.handle(.enter, ctx: ctx) else { return XCTFail("no list") }
        _ = styles.handle(.enter, ctx: ctx)
        XCTAssertNil(form.message)

        form.message = "refused"
        try select(.hide)
        guard case .route(.push(let hide)) = form.handle(.enter, ctx: ctx) else { return XCTFail("no list") }
        _ = hide.handle(.enter, ctx: ctx)
        XCTAssertEqual(form.recipe.hidden.count, 1)
        XCTAssertNil(form.message)
    }

    /// As in a profile edited by hand.
    func testAValueThatIsNotListedGivesWayToAnyOption() async throws {
        for (key, expected) in [([KeyEvent.enter, .enter], 5), ([.right], 5), ([.left], 50)] {
            form.recipe.contours = true
            form.recipe.contourInterval = 15
            try select(.interval)
            for key in key { press(key) }
            XCTAssertEqual(form.recipe.contourInterval, expected)
        }
    }

    /// As in the settings.
    func testARelativeOutputFolderIsRefused() async throws {
        let was = form.recipe.outputDirectory, deep = String(repeating: "/maps", count: 20)
        try select(.output)
        func typed(_ path: String) {
            press(.enter)
            for _ in form.entry?.text ?? "" { press(.backspace) }
            press(.paste(path), .enter)
        }
        typed("maps")
        XCTAssertEqual(form.recipe.outputDirectory, was)
        XCTAssertEqual(form.message, t("%@ is not a full path — start it at the root or with ~/", "maps"))
        typed(Paths.home.nativePath + deep)
        XCTAssertNil(form.message)
        typed("maps" + deep)
        XCTAssertTrue(drawn(width: 64).contains("at the root or with ~/"), "the reason is seen")
    }

    func testTheReservedFamilyIsSteppedOver() async throws {
        let reserved = try XCTUnwrap(FamilyID.reserved.first)
        try select(.familyID)
        form.recipe.familyID = reserved - 1
        press(.right)
        XCTAssertEqual(form.recipe.familyID, reserved + 1)
        press(.left)
        XCTAssertEqual(form.recipe.familyID, reserved - 1)
    }

    /// Land past the overlap of the tile has no cover.
    func testTheLandOverlapIsNoWiderThanTheTiles() async throws {
        let form = RecipeForm(mode: .build, recipe: form.recipe, hasSeamPatch: true), step = BuildChoices.overlapStep
        form.recipe.shapeOverlap = 2 * step
        form.recipe.landOverlap = 2 * step
        form.list.selected = try XCTUnwrap(form.fields.firstIndex(of: .overlap))
        _ = form.handle(.left, ctx: ctx)
        XCTAssertEqual([form.recipe.shapeOverlap, form.recipe.landOverlap], [step, step])
    }

    /// The windows of a plan are of its own ladder.
    func testAPlanBringsItsLadder() async throws {
        let store = ZoomPlanStore(ctx.settings), plan = store.copy(.standard, named: "zz ladder")
        defer { store.delete(plan.id) }
        let form = RecipeFormFixture.form()
        form.tick(ctx)
        XCTAssertNotEqual(form.recipe.levels.id, plan.levelsID)
        let choice = try XCTUnwrap(RecipeFormChoices(form: form, ctx: ctx).choice(for: .zoomPlan))
        _ = choice.choose(try XCTUnwrap(choice.options.firstIndex(of: RecipeLabel.plan(plan))))
        XCTAssertEqual(form.recipe.zoomPlan, plan)
        XCTAssertEqual(form.recipe.levels.id, plan.levelsID)

        var changed = plan
        changed.windows["trails"] = ZoomWindow(finest: 0, coarsest: 1)
        store.save(changed)
        form.tick(ctx)
        XCTAssertEqual(form.recipe.zoomPlan, changed, "changed by another kmap")
    }
}
