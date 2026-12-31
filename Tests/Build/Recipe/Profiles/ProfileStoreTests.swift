import XCTest

@testable import kmap

final class ProfileStoreTests: XCTestCase {
    private var store: SettingsStore!

    override func setUp() {
        super.setUp()
        // The settings of the test run, put back after.
        store = SettingsStore()
        let profiles = store.settings.profiles
        let last = store.settings.lastProfileID
        addTeardownBlock { [store] in
            store?.update {
                $0.profiles = profiles; $0.lastProfileID = last
            }
        }
        store.update {
            $0.profiles = [BuildProfile(id: "base", name: "Base")]
            $0.lastProfileID = "base"
        }
    }

    func testTheFirstRunMakesAProfileToOpenOn() {
        store.update {
            $0.profiles = []; $0.lastProfileID = ""
        }
        XCTAssertEqual(ProfileStore(store).all.count, 1)
        XCTAssertEqual(ProfileStore(store).current.id, ProfileStore(store).all[0].id)
        XCTAssertFalse(ProfileStore(store).current.name.isEmpty)
    }

    func testANameAlreadyTakenIsNumberedRatherThanDuplicated() {
        let first = ProfileStore(store).add(named: "Garmin")
        let second = ProfileStore(store).add(named: "Garmin")
        let third = ProfileStore(store).add(named: "garmin")
        XCTAssertEqual(first.name, "Garmin")
        XCTAssertEqual(second.name, "Garmin 2")
        XCTAssertEqual(third.name, "garmin 3")
    }

    func testTwoRunsAddingOneNameAtOnceGetTwoNames() {
        let elsewhere = SettingsStore()
        let here = ProfileStore(store).add(named: "Garmin")
        let there = ProfileStore(elsewhere).add(named: "Garmin")
        XCTAssertEqual(here.name, "Garmin")
        XCTAssertEqual(there.name, "Garmin 2")
        XCTAssertEqual(ProfileStore(SettingsStore()).all.filter { $0.name.hasPrefix("Garmin") }.count, 2)
    }

    func testTwoFirstRunsAtOnceLeaveOneFirstProfile() {
        store.update {
            $0.profiles = []; $0.lastProfileID = ""
        }
        FileTools.removeIfPresent(Paths.settingsFile)
        let first = SettingsStore(), second = SettingsStore()
        XCTAssertFalse(FileTools.isTaken(Paths.settingsFile), "nothing has changed yet")
        for each in [first, second] {
            XCTAssertNotNil(ProfileStore(each).change(ProfileStore(first).current.id) { _, _ in })
        }
        XCTAssertEqual(ProfileStore(SettingsStore()).all.map(\.id), [ProfileStore(second).current.id])
    }

    func testDeletingWhatAnotherRunLeftLastSaysNothingWasDeleted() {
        let second = ProfileStore(store).add(named: "Second")
        let stale = SettingsStore()
        store.update {
            $0.profiles = [second]; $0.lastProfileID = second.id
        }
        XCTAssertFalse(ProfileStore(stale).delete(second.id))
        XCTAssertEqual(ProfileStore(SettingsStore()).all.map(\.id), [second.id])
    }

    func testRenamingKeepsTheProfilesOwnNameAvailableToIt() {
        let profile = ProfileStore(store).add(named: "Etrex")
        ProfileStore(store).rename(profile.id, to: "Etrex")
        XCTAssertEqual(
            ProfileStore(store).profile(profile.id)?.name,
            "Etrex",
            "renaming a profile to what it is already called is not a clash"
        )
    }

    func testWhichProfileTheBuildScreenOpensOnIsRemembered() {
        let profile = ProfileStore(store).add(named: "Roaming")
        ProfileStore(store).use(profile.id)
        XCTAssertEqual(ProfileStore(store).current.id, profile.id)
        XCTAssertEqual(ProfileStore(SettingsStore()).current.id, profile.id)
    }

    /// Another kmap has changed the profile, and then deleted it.
    func testOnlyTheEditedChoicesAreSaved() throws {
        let profile = ProfileStore(store).add(named: "Detailed"), elsewhere = ProfileStore(SettingsStore())
        var edited = profile.choices
        edited.contourInterval = 20
        let edit = ChoicesEdit(old: profile.choices, new: edited)
        elsewhere.rename(profile.id, to: "Renamed")
        XCTAssertNotNil(elsewhere.change(profile.id) { now, _ in now.choices.routable = false })

        ProfileStore(store).save(edit, of: profile)
        let saved = try XCTUnwrap(ProfileStore(SettingsStore()).profile(profile.id))
        XCTAssertEqual(saved.name, "Renamed")
        XCTAssertEqual(saved.choices.contourInterval, 20)
        XCTAssertFalse(saved.choices.routable)
        XCTAssertEqual(store.settings.profiles.filter { $0.id == profile.id }.count, 1)

        XCTAssertTrue(elsewhere.delete(profile.id))
        elsewhere.add(named: "Detailed")
        ProfileStore(store).save(edit, of: profile)
        XCTAssertEqual(ProfileStore(SettingsStore()).profile(profile.id)?.choices, edited)
        XCTAssertEqual(ProfileStore(SettingsStore()).profile(profile.id)?.name, "Detailed 2")
    }

    func testTheLastProfileStaysBecauseTheBuildScreenOpensOnOne() {
        store.update {
            $0.profiles = [BuildProfile(id: "only", name: "Only")]
            $0.lastProfileID = "only"
        }
        XCTAssertFalse(ProfileStore(store).delete("only"))
        XCTAssertEqual(ProfileStore(store).all.count, 1)
    }

    func testDeletingTheOneInUseMovesTheChoiceToAnotherRatherThanToNothing() {
        let kept = ProfileStore(store).add(named: "Kept")
        let going = ProfileStore(store).add(named: "Going")
        ProfileStore(store).use(going.id)

        XCTAssertTrue(ProfileStore(store).delete(going.id))
        XCTAssertNil(ProfileStore(store).profile(going.id))
        XCTAssertNotEqual(ProfileStore(store).current.id, going.id)
        XCTAssertFalse(ProfileStore(store).current.id.isEmpty)
        XCTAssertNotNil(ProfileStore(store).profile(kept.id))
    }

    /// Possible in a file edited by hand.
    func testTheExactNameComesFirst() {
        let store = SettingsStore(), kept = store.settings.profiles
        addTeardownBlock { store.update { $0.profiles = kept } }
        store.update { $0.profiles = [BuildProfile(id: "1", name: "gps"), BuildProfile(id: "2", name: "GPS")] }
        XCTAssertEqual(ProfileStore(store).profile(named: "GPS")?.id, "2")
        XCTAssertEqual(ProfileStore(store).profile(named: "gps")?.id, "1")
        XCTAssertNotNil(ProfileStore(store).profile(named: "Gps"))
    }
}
