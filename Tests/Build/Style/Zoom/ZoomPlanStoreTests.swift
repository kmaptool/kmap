import XCTest

@testable import kmap

final class ZoomPlanStoreTests: XCTestCase {
    private func store() -> SettingsStore {
        let store = SettingsStore()
        for plan in ZoomPlanStore(store).all where !plan.isBuiltin { ZoomPlanStore(store).delete(plan.id) }
        return store
    }

    func testTheShippedPlansComeFirstAndCannotBeChanged() {
        let settings = store()
        XCTAssertEqual(ZoomPlanStore(settings).all.prefix(2).map(\.id), ZoomPlan.builtins.map(\.id))
        var edited = ZoomPlan.asMeasured
        edited.windows["trails"] = ZoomWindow(finest: 0, coarsest: 1)
        ZoomPlanStore(settings).save(edited)
        XCTAssertEqual(ZoomPlanStore(settings).plan(ZoomPlan.asMeasured.id)?.windows, [:])
        XCTAssertFalse(ZoomPlanStore(settings).delete(ZoomPlan.asMeasured.id))
    }

    func testACopyIsHowAPlanIsMadeAndSavingUpdatesIt() {
        let settings = store()
        var copy = ZoomPlanStore(settings).copy(.asMeasured, named: "Hiking")
        XCTAssertFalse(copy.isBuiltin)
        XCTAssertNotEqual(copy.id, ZoomPlan.asMeasured.id)

        copy.windows["trails"] = ZoomWindow(finest: 0, coarsest: 2)
        ZoomPlanStore(settings).save(copy)
        XCTAssertEqual(ZoomPlanStore(settings).plan(copy.id)?.windows["trails"]?.count, 3)
        XCTAssertEqual(ZoomPlanStore(settings).all.filter { $0.id == copy.id }.count, 1, "updated, not added again")

        let fresh = ZoomPlan(id: "made-elsewhere", name: "Imported", levelsID: LevelsProfile.smooth.id)
        ZoomPlanStore(settings).save(fresh)
        XCTAssertNotNil(ZoomPlanStore(settings).plan("made-elsewhere"))
        XCTAssertTrue(ZoomPlanStore(settings).delete(copy.id))
        XCTAssertNil(ZoomPlanStore(settings).plan(copy.id))
    }

    func testANameIsNeverHeldTwice() {
        let settings = store()
        let first = ZoomPlanStore(settings).copy(.asMeasured, named: "Hiking")
        let second = ZoomPlanStore(settings).copy(.asMeasured, named: "hiking")
        XCTAssertEqual(first.name, "Hiking")
        XCTAssertEqual(second.name, "hiking 2")
        XCTAssertEqual(ZoomPlanStore(settings).uniqueName("  "), "Zoom plan")
        XCTAssertEqual(
            ZoomPlanStore(settings).uniqueName("Hiking", ignoring: first.id),
            "Hiking",
            "a plan may keep its own name"
        )
    }

    func testRenamingKeepsNamesUniqueAndIgnoresABlank() {
        let settings = store()
        let first = ZoomPlanStore(settings).copy(.asMeasured, named: "Hiking")
        let second = ZoomPlanStore(settings).copy(.asMeasured, named: "Cycling")
        ZoomPlanStore(settings).rename(second.id, to: "  Hiking ")
        XCTAssertEqual(ZoomPlanStore(settings).plan(second.id)?.name, "Hiking 2")
        ZoomPlanStore(settings).rename(second.id, to: "   ")
        XCTAssertEqual(ZoomPlanStore(settings).plan(second.id)?.name, "Hiking 2", "a blank name is not a name")
        ZoomPlanStore(settings).rename("no-such-plan", to: "Ghost")
        XCTAssertEqual(ZoomPlanStore(settings).plan(first.id)?.name, "Hiking")
    }

    func testAPlanForAnotherLadderFallsBackToWhatShips() {
        let settings = store()
        let smooth = ZoomPlanStore(settings).copy(.asMeasured, named: "Smooth one")
        XCTAssertEqual(ZoomPlanStore(settings).plan(smooth.id, forLevels: LevelsProfile.smooth.id).id, smooth.id)
        XCTAssertEqual(
            ZoomPlanStore(settings).plan(smooth.id, forLevels: LevelsProfile.standard.id).id,
            ZoomPlan.standard.id
        )
        XCTAssertEqual(
            ZoomPlanStore(settings).plan("deleted-since", forLevels: LevelsProfile.smooth.id).id,
            ZoomPlan.asMeasured.id
        )
        XCTAssertEqual(ZoomPlan.builtin(forLevels: "no-such-ladder").id, ZoomPlan.asMeasured.id)
    }

    func testAPlanFromAnOlderSettingsFileStillLoads() throws {
        // 1 throw would lose every plan in the file.
        let old = Data(#"{"name": "Old plan", "shifts": {"trails": 1}}"#.utf8)
        let plan = try JSONDecoder().decode(ZoomPlan.self, from: old)
        XCTAssertEqual(plan.name, "Old plan")
        XCTAssertEqual(plan.levelsID, LevelsProfile.smooth.id)
        XCTAssertFalse(plan.movesAnything, "a shift cannot become a window without the style")
        XCTAssertFalse(plan.id.isEmpty)
    }

    func testANameIsUniqueInTheFileAndNotOnlyInTheCopy() {
        let first = store(), second = SettingsStore()
        let made = [first, second].map { ZoomPlanStore($0).copy(.asMeasured, named: "Race").name }
        XCTAssertEqual(made, ["Race", "Race 2"])
        let third = SettingsStore()
        let other = ZoomPlanStore(third).copy(.asMeasured, named: "Ride").id
        let id = ZoomPlanStore(first).copy(.asMeasured, named: "Walk").id
        ZoomPlanStore(third).rename(other, to: "Walk")
        XCTAssertEqual(ZoomPlanStore(SettingsStore()).plan(id)?.name, "Walk")
        XCTAssertEqual(ZoomPlanStore(SettingsStore()).plan(other)?.name, "Walk 2")
    }
}
