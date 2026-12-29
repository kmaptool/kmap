import XCTest

@testable import kmap

final class StartingChoicesTests: XCTestCase {
    private var store: SettingsStore!

    override func setUp() {
        super.setUp()
        store = SettingsStore()
        let profiles = store.settings.profiles
        let last = store.settings.lastProfileID
        addTeardownBlock { [store] in
            store?.update {
                $0.profiles = profiles; $0.lastProfileID = last
            }
        }
        var coarse = BuildChoices()
        coarse.contourInterval = 50
        coarse.styleID = "typ:borrowed"
        coarse.demLayer = false
        store.update {
            $0.profiles = [
                BuildProfile(id: "a", name: "Handheld", choices: coarse),
                BuildProfile(id: "b", name: "Оregon")
            ]
            $0.lastProfileID = "b"
        }
    }

    func testNoFlagMeansNoProfileAtAll() {
        // "b" is the one the interface opens on.
        XCTAssertEqual(StartingChoices.of(profile: nil, in: store), StartingChoices.bare)
        XCTAssertEqual(ProfileStore(store).current.id, "b")
    }

    func testABareCommandLineAddsNothing() {
        XCTAssertEqual(StartingChoices.bare.styleID, "plain")
        XCTAssertFalse(StartingChoices.bare.contours)
        XCTAssertFalse(StartingChoices.bare.demLayer)
        // No effect without the DEM.
        XCTAssertTrue(StartingChoices.bare.fixSummits)
        XCTAssertFalse(StartingChoices.bare.routable)
        XCTAssertFalse(StartingChoices.bare.searchIndex)
        XCTAssertFalse(StartingChoices.bare.splitNameIndex)
        XCTAssertFalse(StartingChoices.bare.houseNumbers)
        XCTAssertFalse(StartingChoices.bare.generateSea)
        XCTAssertFalse(StartingChoices.bare.customPOIs)
        XCTAssertFalse(StartingChoices.bare.healRoadEnds)
        XCTAssertEqual(StartingChoices.bare.descriptions, DescriptionCarrier.off.rawValue)
        XCTAssertTrue(StartingChoices.bare.hiddenFeatures.isEmpty)
    }

    func testTheDefaultStyleFromSettingsDoesNotReachACommandLine() {
        let stored = store.settings.defaultStyleID
        addTeardownBlock { [store] in store?.update { $0.defaultStyleID = stored } }

        store.update { $0.defaultStyleID = "typ:whatever-was-made-default" }
        XCTAssertEqual(StartingChoices.of(profile: nil, in: store)?.styleID, "plain")
        XCTAssertEqual(StartingChoices.of(profile: "Handheld", in: store)?.styleID, "typ:borrowed")
    }

    func testANameOnTheCommandLineStartsFromThatProfile() {
        XCTAssertEqual(StartingChoices.of(profile: "Handheld", in: store)?.contourInterval, 50)
        XCTAssertEqual(StartingChoices.of(profile: "Handheld", in: store)?.styleID, "typ:borrowed")
        XCTAssertEqual(StartingChoices.of(profile: "Handheld", in: store)?.demLayer, false)
    }

    func testTheNameIsNotFussyAboutCase() {
        XCTAssertEqual(StartingChoices.of(profile: "handheld", in: store)?.contourInterval, 50)
        XCTAssertEqual(StartingChoices.of(profile: "HANDHELD", in: store)?.contourInterval, 50)
    }

    func testANameNothingAnswersToIsRefusedRatherThanFallenBackFrom() {
        XCTAssertNil(StartingChoices.of(profile: "Montana", in: store))
        // Nor is a prefix a match.
        XCTAssertNil(StartingChoices.of(profile: "GPS", in: store))
        XCTAssertNil(StartingChoices.of(profile: "", in: store))
    }

    func testABuildLeavesEveryProfileExactlyWhereItWas() {
        let before = store.settings.profiles
        _ = StartingChoices.of(profile: "Handheld", in: store)
        _ = StartingChoices.of(profile: nil, in: store)
        _ = StartingChoices.of(profile: "nothing called this", in: store)

        XCTAssertEqual(store.settings.profiles, before)
        XCTAssertEqual(ProfileStore(store).current.id, "b")
        let reread = SettingsStore()
        XCTAssertEqual(reread.settings.profiles, before)
        XCTAssertEqual(ProfileStore(reread).current.id, "b")
    }
}
