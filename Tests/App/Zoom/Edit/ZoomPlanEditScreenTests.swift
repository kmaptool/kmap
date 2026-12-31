import XCTest

@testable import kmap

/// On a terminal too short for all families the grid scrolls with the cursor, so that a space never
/// edits a hidden row.
@MainActor
final class ZoomPlanEditScreenTests: ScreenTestCase {
    func testTheCursorsFamilyIsAlwaysDrawn() async {
        let ctx = AppContext()
        let screen = ZoomPlanEditScreen(plan: ZoomPlan.builtins[0], settings: ctx.settings)
        func drawn() -> String {
            let surface = Surface()
            surface.resize(80, 24)
            surface.clear(ctx.theme.base)
            screen.render(into: surface, rect: Rect(x: 0, y: 2, w: 80, h: 20), ctx: ctx)
            return stripControlSequences(surface.compose())
        }
        let count = ZoomPlanEditRow.all.count
        XCTAssertGreaterThan(count, 15, "more families than an 80x24 terminal shows")
        for at in 1..<count {
            screen.list.selected = at
            guard case .family(let family) = ZoomPlanEditRow.all[at] else { continue }
            XCTAssertTrue(drawn().contains(family.name), "\(family.name) at row \(at)")
        }
        screen.list.selected = 1
        guard case .family(let first) = ZoomPlanEditRow.all[1] else { return XCTFail() }
        XCTAssertTrue(drawn().contains(first.name), "back at the top")
    }

    /// The refused change stays in this run and is written by the next save.
    func testTheProfilesFollowTheLadderAfterARefusal() async throws {
        let store = ctx.settings, kept = store.settings
        addTeardownBlock { @MainActor in store.update { $0 = kept } }
        let plan = ZoomPlanStore(store).copy(.asMeasured, named: "zz")
        var choices = BuildChoices()
        (choices.zoomPlanID, choices.levelsID) = (plan.id, plan.levelsID)
        store.update { $0.profiles = [BuildProfile(name: "a", choices: choices)] }
        let old = try XCTUnwrap(LevelsProfile.all.firstIndex { $0.id == plan.levelsID })
        let other = old == 0 ? 1 : 0, keys: [KeyEvent] = [.enter, old == 0 ? .down : .up, .enter]
        func change() -> ZoomPlanEditScreen {
            let screen = ZoomPlanEditScreen(plan: plan, settings: store)
            drawn(screen)
            for key in keys { press(key, on: screen) }
            XCTAssertEqual(screen.plan.levelsID, LevelsProfile.all[other].id)
            return screen
        }

        try withoutSettingsFile { XCTAssertEqual(change().message, store.saveFailure.map(Notice.unsaved)) }
        XCTAssertNotNil(store.saveFailure)
        let shown = try XCTUnwrap(ZoomPlanStore(store).plan(plan.id))
        let reopened = ZoomPlanEditScreen(plan: shown, settings: store)
        drawn(reopened)
        press(.down, .char("0"), on: reopened)
        XCTAssertNil(reopened.message)
        let saved = SettingsStore().settings
        XCTAssertEqual(saved.zoomPlans.first { $0.id == plan.id }?.levelsID, LevelsProfile.all[other].id)
        XCTAssertEqual(saved.profiles.map(\.choices.levelsID), [LevelsProfile.all[other].id])

        store.update {
            $0.zoomPlans = [plan]
            $0.profiles = [BuildProfile(name: "a", choices: choices)]
        }
        let message = change().message
        XCTAssertTrue(message?.contains(LevelsProfile.all[other].name) == true, message ?? "")
        XCTAssertTrue(message?.contains("1") == true, message ?? "")
    }

    /// The windows are lost with the ladder.
    func testAChangeOfLadderAsksBeforeItDropsTheWindows() async throws {
        let store = ctx.settings
        let plan = ZoomPlanStore(store).copy(.asMeasured, named: "zz asks")
        defer { ZoomPlanStore(store).delete(plan.id) }
        var moved = plan
        moved.windows["trails"] = ZoomWindow(finest: 0, coarsest: 1)
        ZoomPlanStore(store).save(moved)
        let screen = ZoomPlanEditScreen(plan: moved, settings: store)
        drawn(screen)
        let old = try XCTUnwrap(LevelsProfile.all.firstIndex { $0.id == plan.levelsID })
        for key: KeyEvent in [.enter, old == 0 ? .down : .up, .enter] { press(key, on: screen) }
        XCTAssertNotNil(screen.changingLadder)
        press(.esc, on: screen)
        XCTAssertEqual(ZoomPlanStore(store).plan(plan.id)?.windows, moved.windows)
    }

    func testABuiltinPlanIsNotChanged() async {
        let screen = ZoomPlanEditScreen(plan: .asMeasured, settings: ctx.settings)
        drawn(screen)
        press(.enter, on: screen)
        XCTAssertNil(screen.picking)
        for key: KeyEvent in [.down, .char("0"), .char(" ")] {
            press(key, on: screen)
            XCTAssertEqual(screen.plan, .asMeasured)
        }
        XCTAssertEqual(screen.message, t("this plan ships with kmap — copy it to make changes"))
    }
}
