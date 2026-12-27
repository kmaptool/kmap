import XCTest

@testable import kmap

final class ProfileStoreTests: XCTestCase {
    private var store: SettingsStore!

    override func setUp() {
        super.setUp()
        // The real store; the settings file is put back after.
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

    private var region: Region {
        Region(
            id: "continent/inland-region",
            name: "Inland Region",
            parentID: "continent",
            pbfURL: URL(string: "https://example.invalid/inland-region.osm.pbf"),
            bbox: BBox(minLon: 9, minLat: 46, maxLon: 17, maxLat: 49),
            boxes: []
        )
    }

    private var style: MapStyle {
        MapStyle(
            id: "plain",
            name: "Plain",
            summary: "",
            origin: .builtin,
            styleDirectory: StyleFolders.base,
            typURL: nil,
            familyID: 6324,
            productID: 1
        )
    }

    private func recipe() -> BuildRecipe {
        BuildRecipe(
            region: region,
            style: style,
            outputDirectory: URL(fileURLWithPath: "/maps")
        )
    }

    func testEveryChoiceSurvivesTheTripIntoARecipeAndBackOut() {
        // A field missing from 1 side of the round trip fails here.
        var choices = BuildChoices()
        choices.contours = false
        choices.contourInterval = 25
        choices.demLayer = false
        choices.fixSummits = false
        choices.demSources = "copernicus1"
        choices.levelsID = LevelsProfile.standard.id
        choices.labelLanguageID = LabelLanguage.russian.id
        choices.codePage = 1251
        choices.routable = false
        choices.healRoadEnds = true
        choices.searchIndex = false
        choices.splitNameIndex = false
        choices.houseNumbers = false
        choices.generateSea = false
        choices.descriptions = BuildRecipe.DescriptionCarrier.inName.rawValue
        choices.customPOIs = true
        choices.hiddenFeatures = ["benches", "ford"]
        choices.splitMode = "custom"
        choices.parts = 3
        choices.format = OutputFormat.both.rawValue
        choices.productName = "Lorem Ipsum Map"

        var map = recipe()
        map.apply(choices, style: style, regionCodePage: 1252, plans: ZoomPlan.builtins)
        XCTAssertEqual(map.choices, choices)
    }

    func testWhatBelongsToTheMapIsLeftWhereItIs() {
        // 2 maps with 1 family id hide each other on the device.
        var map = recipe()
        map.familyID = 6377
        map.apply(BuildChoices(), style: style, regionCodePage: 1252, plans: ZoomPlan.builtins)

        XCTAssertEqual(map.familyID, 6377)
        XCTAssertEqual(map.region.id, "continent/inland-region")
        XCTAssertEqual(map.outputDirectory.path, "/maps")
    }

    func testAProfileThatLeavesTheCodePageOpenTakesTheRegionsOwn() {
        var choices = BuildChoices()
        choices.codePage = 0

        var cyrillic = recipe()
        cyrillic.apply(choices, style: style, regionCodePage: 1251, plans: ZoomPlan.builtins)
        XCTAssertEqual(cyrillic.codePage, 1251)

        var western = recipe()
        western.apply(choices, style: style, regionCodePage: 1252, plans: ZoomPlan.builtins)
        XCTAssertEqual(western.codePage, 1252)

        // The profile has the page of the region.
        XCTAssertTrue(cyrillic.matches(choices, regionCodePage: 1251, askedStyleID: "plain"))
        XCTAssertTrue(western.matches(choices, regionCodePage: 1252, askedStyleID: "plain"))
    }

    func testHiddenFeaturesInAnyOrderAreTheSameChoice() {
        // The recipe holds a set.
        var choices = BuildChoices()
        choices.hiddenFeatures = [
            "power-tower", "barriers-fence", "amenity-public_building",
            "barriers-fence"
        ]

        var map = recipe()
        map.apply(choices, style: style, regionCodePage: 1252, plans: ZoomPlan.builtins)
        XCTAssertTrue(map.matches(choices, regionCodePage: 1252, askedStyleID: "plain"))
    }

    func testAStyleThatIsNotThereIsNotAChange() {
        var choices = BuildChoices()
        choices.styleID = "typ:borrowed"

        var map = recipe()
        map.apply(choices, style: nil, regionCodePage: 1252, plans: ZoomPlan.builtins)
        XCTAssertEqual(map.style.id, "plain", "the stand-in stays")
        XCTAssertTrue(
            map.matches(
                choices,
                regionCodePage: 1252,
                askedStyleID: "typ:borrowed"
            )
        )
    }

    func testAnEditedFormReadsAsEditedAndTheProfileIsUntouched() {
        let profile = BuildProfile(name: "Garmin 67", choices: BuildChoices())
        var map = recipe()
        map.apply(profile.choices, style: style, regionCodePage: 1252, plans: ZoomPlan.builtins)
        XCTAssertTrue(map.matches(profile.choices, regionCodePage: 1252, askedStyleID: "plain"))

        map.contourInterval = 50
        XCTAssertFalse(
            map.matches(
                profile.choices,
                regionCodePage: 1252,
                askedStyleID: "plain"
            )
        )
        XCTAssertEqual(
            profile.choices.contourInterval,
            10,
            "a change on the build form must not reach the profile"
        )
    }

    func testLatinNamesComeFirstThenCyrillicAndEachAlphabetIsInItsOwnOrder() {
        let names = ["Ястреб", "garmin 67", "Авто", "Zumo", "Alpha", "яхта", "Ёлка", "Едем"]
        let sorted = names.map { BuildProfile(name: $0) }
            .sorted(by: BuildProfile.precedes)
            .map(\.name)
        XCTAssertEqual(
            sorted,
            ["Alpha", "garmin 67", "Zumo", "Авто", "Едем", "Ёлка", "Ястреб", "яхта"]
        )
    }

    func testTheOrderDoesNotDependOnWhichLanguageTheInterfaceIsSpeaking() {
        let was = L10n.current
        defer { L10n.use(was) }
        let names = ["Zumo", "Авто", "Alpha", "Ёлка"].map { BuildProfile(name: $0) }

        L10n.use(.en)
        let english = names.sorted(by: BuildProfile.precedes).map(\.name)
        L10n.use(.ru)
        let russian = names.sorted(by: BuildProfile.precedes).map(\.name)
        XCTAssertEqual(english, russian)
        XCTAssertEqual(english, ["Alpha", "Zumo", "Авто", "Ёлка"])
    }

    func testTheFirstRunMakesAProfileToOpenOn() {
        store.update {
            $0.profiles = []; $0.lastProfileID = ""
        }
        XCTAssertEqual(store.profiles.count, 1)
        XCTAssertEqual(store.currentProfile.id, store.profiles[0].id)
        XCTAssertFalse(store.currentProfile.name.isEmpty)
    }

    func testANameAlreadyTakenIsNumberedRatherThanDuplicated() {
        let first = store.addProfile(named: "Garmin")
        let second = store.addProfile(named: "Garmin")
        let third = store.addProfile(named: "garmin")
        XCTAssertEqual(first.name, "Garmin")
        XCTAssertEqual(second.name, "Garmin 2")
        XCTAssertEqual(third.name, "garmin 3")
    }

    /// Each holds a copy read before the other wrote.
    func testTwoRunsAddingOneNameAtOnceGetTwoNames() {
        let elsewhere = SettingsStore()
        let here = store.addProfile(named: "Garmin")
        let there = elsewhere.addProfile(named: "Garmin")
        XCTAssertEqual(here.name, "Garmin")
        XCTAssertEqual(there.name, "Garmin 2")
        XCTAssertEqual(SettingsStore().profiles.filter { $0.name.hasPrefix("Garmin") }.count, 2)
    }

    func testTwoFirstRunsAtOnceLeaveOneFirstProfile() {
        store.update {
            $0.profiles = []; $0.lastProfileID = ""
        }
        FileTools.removeIfPresent(Paths.settingsFile)
        let first = SettingsStore(), second = SettingsStore()
        XCTAssertFalse(FileTools.isTaken(Paths.settingsFile), "nothing has changed yet")
        for each in [first, second] { XCTAssertNotNil(each.changeProfile(first.currentProfile.id) { _, _ in }) }
        XCTAssertEqual(SettingsStore().profiles.map(\.id), [second.currentProfile.id])
    }

    func testDeletingWhatAnotherRunLeftLastSaysNothingWasDeleted() {
        let second = store.addProfile(named: "Second")
        let stale = SettingsStore()
        store.update {
            $0.profiles = [second]; $0.lastProfileID = second.id
        }
        XCTAssertFalse(stale.deleteProfile(second.id))
        XCTAssertEqual(SettingsStore().profiles.map(\.id), [second.id])
    }

    func testRenamingKeepsTheProfilesOwnNameAvailableToIt() {
        let profile = store.addProfile(named: "Etrex")
        store.renameProfile(profile.id, to: "Etrex")
        XCTAssertEqual(
            store.profile(profile.id)?.name,
            "Etrex",
            "renaming a profile to what it is already called is not a clash"
        )
    }

    func testWhichProfileTheBuildScreenOpensOnIsRemembered() {
        let profile = store.addProfile(named: "Roaming")
        store.useProfile(profile.id)
        XCTAssertEqual(store.currentProfile.id, profile.id)
        XCTAssertEqual(SettingsStore().currentProfile.id, profile.id)
    }

    func testSavingAProfileWritesOverTheOneItCameFrom() {
        var profile = store.addProfile(named: "Detailed")
        profile.choices.contourInterval = 20
        store.saveProfile(profile)
        XCTAssertEqual(store.profile(profile.id)?.choices.contourInterval, 20)
        XCTAssertEqual(store.settings.profiles.filter { $0.id == profile.id }.count, 1)
    }

    func testTheLastProfileStaysBecauseTheBuildScreenOpensOnOne() {
        store.update {
            $0.profiles = [BuildProfile(id: "only", name: "Only")]
            $0.lastProfileID = "only"
        }
        XCTAssertFalse(store.deleteProfile("only"))
        XCTAssertEqual(store.profiles.count, 1)
    }

    func testDeletingTheOneInUseMovesTheChoiceToAnotherRatherThanToNothing() {
        let kept = store.addProfile(named: "Kept")
        let going = store.addProfile(named: "Going")
        store.useProfile(going.id)

        XCTAssertTrue(store.deleteProfile(going.id))
        XCTAssertNil(store.profile(going.id))
        XCTAssertNotEqual(store.currentProfile.id, going.id)
        XCTAssertFalse(store.currentProfile.id.isEmpty)
        XCTAssertNotNil(store.profile(kept.id))
    }

    func testTheHiddenSetIsCanonicalOnEveryWrite() throws {
        var choices = BuildChoices()
        choices.hiddenFeatures = ["power-tower", "barriers-fence", "power-tower"]
        XCTAssertEqual(choices.hiddenFeatures, ["barriers-fence", "power-tower"])

        let json = """
            {"hiddenFeatures": ["z-last", "a-first", "a-first"]}
            """
        let decoded = try JSONDecoder().decode(BuildChoices.self, from: Data(json.utf8))
        XCTAssertEqual(decoded.hiddenFeatures, ["a-first", "z-last"])
    }

    func testAnIntervalTheTracerCannotUseReadsAsTheDefault() throws {
        for bad in [0, -5, 5000] {
            let decoded = try JSONDecoder().decode(BuildChoices.self, from: Data(#"{"contourInterval": \#(bad)}"#.utf8))
            XCTAssertEqual(decoded.contourInterval, BuildChoices().contourInterval, "\(bad)")
        }
        let kept = try JSONDecoder().decode(BuildChoices.self, from: Data(#"{"contourInterval": 25}"#.utf8))
        XCTAssertEqual(kept.contourInterval, 25)
    }

    func testAProfileCarriesTheMapNameAndDropsOneTheHeaderCannotHold() throws {
        var choices = BuildChoices()
        choices.productName = "Lorem Ipsum Map"
        var map = recipe()
        map.apply(choices, style: style, regionCodePage: 1252, plans: ZoomPlan.builtins)
        XCTAssertEqual(map.productName, "Lorem Ipsum Map")
        XCTAssertEqual(map.choices.productName, "Lorem Ipsum Map")
        let saved = try JSONDecoder().decode(BuildChoices.self, from: JSONEncoder().encode(choices))
        XCTAssertEqual(saved.productName, "Lorem Ipsum Map")
        let edited = try JSONDecoder().decode(BuildChoices.self, from: Data(#"{"productName": "Карта"}"#.utf8))
        XCTAssertEqual(edited.productName, "")
        let byName = try JSONDecoder().decode(BuildChoices.self, from: Data(#"{"productName": " kmap "}"#.utf8))
        XCTAssertEqual(byName.productName, "", "the default by its own name")
    }

    func testNewChoicesTakeCopernicusAndSavedOnesKeepTheirSources() throws {
        XCTAssertEqual(BuildChoices().demSources, "copernicus1,copernicus3")
        var settings = Settings()
        SettingsStore.addFirstProfileIfNone(to: &settings)
        XCTAssertEqual(settings.profiles.first?.choices.demSources, "copernicus1,copernicus3")
        let saved = try JSONDecoder().decode(BuildChoices.self, from: Data(#"{"demSources": "view1,view3"}"#.utf8))
        XCTAssertEqual(saved.demSources, "view1,view3")
    }

    /// Names that differ in case alone are possible in a file edited by hand.
    func testTheExactNameComesFirst() {
        let store = SettingsStore(), kept = store.settings.profiles
        addTeardownBlock { store.update { $0.profiles = kept } }
        store.update { $0.profiles = [BuildProfile(id: "1", name: "gps"), BuildProfile(id: "2", name: "GPS")] }
        XCTAssertEqual(store.profile(named: "GPS")?.id, "2")
        XCTAssertEqual(store.profile(named: "gps")?.id, "1")
        XCTAssertNotNil(store.profile(named: "Gps"))
    }
}
