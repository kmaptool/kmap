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

    /// A profile with the plan, one with the plan and its own levels, and one with another plan.
    private func addProfiles(with plan: ZoomPlan, _ other: String, to settings: SettingsStore) {
        settings.update { settings in
            settings.profiles = [(plan.id, plan.levelsID), (plan.id, other), ("other", plan.levelsID)].map {
                var choices = BuildChoices()
                (choices.zoomPlanID, choices.levelsID) = $0
                return BuildProfile(name: "a", choices: choices)
            }
        }
    }

    func testTheProfilesFollowAPlanToAnotherLadder() throws {
        let settings = store(), kept = settings.settings
        defer { settings.update { $0 = kept } }
        var plan = ZoomPlanStore(settings).copy(.asMeasured, named: "Hiking")
        let old = plan.levelsID, new = try XCTUnwrap(LevelsProfile.all.first { $0.id != old }).id
        addProfiles(with: plan, new, to: settings)
        plan.windows["trails"] = ZoomWindow(finest: 0, coarsest: 1)
        XCTAssertEqual(ZoomPlanStore(settings).save(plan), 0)
        plan.levelsID = new
        XCTAssertEqual(ZoomPlanStore(settings).save(plan), 1)
        XCTAssertEqual(settings.settings.profiles.map(\.choices.levelsID), [new, new, old])
        XCTAssertEqual(ZoomPlanStore(settings).plan(plan.id)?.levelsID, new)
    }

    /// Possible while the plan is open here.
    func testTheProfilesFollowAPlanThatAnotherKmapHasDeleted() throws {
        let settings = store(), kept = settings.settings
        defer { settings.update { $0 = kept } }
        var plan = ZoomPlanStore(settings).copy(.asMeasured, named: "Hiking")
        let old = plan.levelsID, new = try XCTUnwrap(LevelsProfile.all.first { $0.id != old }).id
        addProfiles(with: plan, new, to: settings)
        XCTAssertTrue(ZoomPlanStore(SettingsStore()).delete(plan.id))
        plan.levelsID = new
        XCTAssertEqual(ZoomPlanStore(settings).save(plan), 1)
        XCTAssertEqual(settings.settings.profiles.map(\.choices.levelsID), [new, new, old])
        XCTAssertEqual(ZoomPlanStore(settings).plan(plan.id)?.levelsID, new)
    }

    /// The refused change is in the plan, but not in the file.
    func testTheProfilesFollowAPlanAfterARefusedSave() throws {
        let settings = store(), kept = settings.settings
        defer { settings.update { $0 = kept } }
        var plan = ZoomPlanStore(settings).copy(.asMeasured, named: "Hiking")
        let old = plan.levelsID, new = try XCTUnwrap(LevelsProfile.all.first { $0.id != old }).id
        addProfiles(with: plan, new, to: settings)
        plan.levelsID = new
        try withoutSettingsFile { ZoomPlanStore(settings).save(plan) }
        XCTAssertNotNil(settings.saveFailure)

        ZoomPlanStore(settings).save(plan)
        XCTAssertNil(settings.saveFailure)
        let saved = SettingsStore()
        XCTAssertEqual(saved.settings.profiles.map(\.choices.levelsID), [new, new, old])
        XCTAssertEqual(ZoomPlanStore(saved).plan(plan.id)?.levelsID, new)
    }

    func testANameIsNeverHeldTwice() {
        let settings = store()
        let first = ZoomPlanStore(settings).copy(.asMeasured, named: "Hiking")
        let second = ZoomPlanStore(settings).copy(.asMeasured, named: "hiking")
        XCTAssertEqual(first.name, "Hiking")
        XCTAssertEqual(second.name, "hiking 2")
        XCTAssertEqual(ZoomPlanStore(settings).uniqueName("  "), "Zoom plan")
        ZoomPlanStore(settings).rename(first.id, to: "Hiking")
        XCTAssertEqual(ZoomPlanStore(settings).plan(first.id)?.name, "Hiking", "a plan may keep its own name")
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

    /// The editor of a plan does not change its name.
    func testARenameByAnotherKmapIsKept() {
        let settings = store()
        var plan = ZoomPlanStore(settings).copy(.asMeasured, named: "Hiking")
        ZoomPlanStore(SettingsStore()).rename(plan.id, to: "Renamed")
        plan.windows["trails"] = ZoomWindow(finest: 0, coarsest: 1)
        ZoomPlanStore(settings).save(plan)
        let saved = ZoomPlanStore(SettingsStore()).plan(plan.id)
        XCTAssertEqual(saved?.name, "Renamed")
        XCTAssertEqual(saved?.windows, plan.windows)
    }
}
