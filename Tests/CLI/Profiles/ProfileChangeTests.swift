import XCTest

@testable import kmap

final class ProfileChangeTests: XCTestCase {
    private let store = SettingsStore()

    func testThePagesMkgmapTakesAreTaken() {
        for page in ["1253", "866", "65001", "auto", "0"] {
            var choices = BuildChoices()
            XCTAssertEqual(
                ProfileChange(flags: CLIFlags(["--code-page=\(page)"]), settings: store.settings).apply(to: &choices),
                [],
                page
            )
        }
    }

    func testAMapNameIsTakenTrimmedOrRefused() {
        var choices = BuildChoices()
        XCTAssertEqual(
            ProfileChange(flags: CLIFlags(["--map-name= Lorem Ipsum Map "]), settings: store.settings).apply(
                to: &choices
            ),
            []
        )
        XCTAssertEqual(choices.productName, "Lorem Ipsum Map")
        XCTAssertEqual(
            ProfileChange(flags: CLIFlags(["--map-name="]), settings: store.settings).apply(to: &choices),
            []
        )
        XCTAssertEqual(choices.productName, "")
        choices.productName = "Lorem"
        XCTAssertEqual(
            ProfileChange(flags: CLIFlags(["--map-name=kmap"]), settings: store.settings).apply(to: &choices),
            []
        )
        XCTAssertEqual(choices.productName, "", "the default by its own name")
        for bad in ["--map-name=Карта", "--map-name=\(String(repeating: "x", count: 31))", "--map-name=--"] {
            XCTAssertEqual(
                ProfileChange(flags: CLIFlags([bad]), settings: store.settings).apply(to: &choices).count,
                1,
                bad
            )
            // As `kmap build` reads it.
            var asked = BuildOptions(CLIFlags([bad]))
            XCTAssertNil(asked.productName(), bad)
            XCTAssertEqual(asked.refused.count, 1, bad)
            XCTAssertTrue(asked.refused[0].hasPrefix("--map-name "), asked.refused[0])
        }
        // An unquoted name: its later words are not in the message.
        let said = ProfileChange(flags: CLIFlags(["--map-name=Lorem", "Ipsum", "Map"]), settings: store.settings).apply(
            to: &choices
        )
        XCTAssertEqual(said, [BuildArguments.mapNameHint])
        guard case .object(let fields) = ProfileData.of(BuildChoices(), store: store) else {
            return XCTFail("not an object")
        }
        XCTAssertEqual(fields["mapName"], .string("kmap"))
    }

    func testAnOverlapOffItsStepIsRefused() {
        var choices = BuildChoices()
        let refused = ProfileChange(flags: CLIFlags(["--overlap=200", "--land-overlap=60"]), settings: store.settings)
            .apply(
                to: &choices
            )
        XCTAssertEqual(
            refused,
            ["--overlap=200 is not a multiple of 128", "--land-overlap=60 is not a multiple of 128"]
        )
        XCTAssertTrue(
            ProfileChange(flags: CLIFlags(["--overlap=256", "--land-overlap=128"]), settings: store.settings).apply(
                to: &choices
            )
            .isEmpty
        )
        XCTAssertEqual(choices.shapeOverlap, 256)
        XCTAssertEqual(choices.landOverlap, 128)
    }

    /// `--dem=no` would turn the layer on.
    func testASwitchGivenAValueIsRefusedRatherThanTurnedOn() {
        var choices = BuildChoices()
        choices.demLayer = false
        let refused = ProfileChange(flags: CLIFlags(["--dem=no"]), settings: store.settings).apply(to: &choices)
        XCTAssertEqual(refused, ["unexpected value for --dem: write --dem or --no-dem"])
        XCTAssertEqual(
            ProfileChange(flags: CLIFlags(["--lean-index=1"]), settings: store.settings).apply(to: &choices),
            ["unexpected value for --lean-index: write --lean-index"],
            "--no-lean-index is not an option"
        )
        XCTAssertTrue(
            ProfileChange(flags: CLIFlags(["--dem", "--no-sea"]), settings: store.settings).apply(to: &choices).isEmpty
        )
    }

    func testNothingChangesWhereAnythingIsRefused() {
        var choices = BuildChoices()
        let before = choices
        let refused = ProfileChange(flags: CLIFlags(["--interval=50", "--no-dem", "--zz"]), settings: store.settings)
            .apply(to: &choices)
        XCTAssertEqual(refused, ["unknown option for kmap profiles: --zz"])
        XCTAssertEqual(choices, before)
    }

    /// As in a build; left at `fit`, the count would change nothing.
    func testPartsAloneMeanACustomSplit() {
        var choices = BuildChoices()
        XCTAssertEqual(ProfileChange(flags: CLIFlags(["--parts=4"]), settings: store.settings).apply(to: &choices), [])
        XCTAssertEqual(choices.splitMode, "custom")
        XCTAssertEqual(choices.parts, 4)
        let both = CLIFlags(["--parts=2", "--split=country"])
        XCTAssertEqual(ProfileChange(flags: both, settings: store.settings).apply(to: &choices), [])
        XCTAssertEqual(choices.splitMode, "country")
    }

    func testALowerOverlapPullsTheLandOneDown() {
        var choices = BuildChoices()
        choices.shapeOverlap = 2048
        choices.landOverlap = 640
        XCTAssertEqual(
            ProfileChange(flags: CLIFlags(["--overlap=256"]), settings: store.settings).apply(to: &choices),
            []
        )
        XCTAssertEqual(choices.landOverlap, 256)
        XCTAssertEqual(
            ProfileChange(flags: CLIFlags(["--land-overlap=512"]), settings: store.settings).apply(to: &choices),
            ["--land-overlap=512 is greater than --overlap=256 — land would be drawn where the tile has no data"]
        )
    }

    func testEveryFlagReachesItsChoice() throws {
        var choices = BuildChoices()
        choices.contours = false
        choices.demLayer = true
        choices.fixSummits = true
        choices.routable = false
        choices.healRoadEnds = true
        choices.searchIndex = false
        choices.splitNameIndex = true
        choices.houseNumbers = true
        choices.generateSea = false
        choices.customPOIs = false
        let flags = CLIFlags([
            "--contours", "--interval=25", "--no-dem", "--no-summits", "--sources=view3, view1", "--route",
            "--no-repair-ends", "--index", "--no-word-index", "--no-house-numbers", "--sea", "--custom-pois",
            "--style=plain", "--levels=standard", "--labels=ru", "--code-page=1251", "--theme=night",
            "--descriptions=in-name", "--hide=amenity-cafe", "--split=country", "--parts=3", "--format=both",
            "--overlap=512", "--land-overlap=256", "--map-name=Mine"
        ])
        XCTAssertEqual(ProfileChange(flags: flags, settings: store.settings).apply(to: &choices), [])
        var expected = BuildChoices()
        expected.contours = true
        expected.contourInterval = 25
        expected.demLayer = false
        expected.fixSummits = false
        expected.demSources = "view3,view1"
        expected.routable = true
        expected.healRoadEnds = false
        expected.searchIndex = true
        expected.splitNameIndex = false
        expected.houseNumbers = false
        expected.generateSea = true
        expected.customPOIs = true
        expected.styleID = "plain"
        expected.levelsID = LevelsProfile.standard.id
        expected.labelLanguageID = LabelLanguage.russian.id
        expected.codePage = 1251
        expected.theme = "night"
        expected.descriptions = BuildRecipe.DescriptionCarrier.inName.rawValue
        expected.hiddenFeatures = ["amenity-cafe"]
        expected.splitMode = "country"
        expected.parts = 3
        expected.format = "both"
        expected.shapeOverlap = 512
        expected.landOverlap = 256
        expected.productName = "Mine"
        XCTAssertEqual(choices, expected)
    }

    func testAZoomPlanIsStoredByItsIdAndTheBuiltInOneByNone() {
        let plans = store.settings.zoomPlans
        addTeardownBlock { [store] in store.update { $0.zoomPlans = plans } }
        store.update { $0.zoomPlans = [ZoomPlan(id: "p1", name: "Mine", levelsID: LevelsProfile.smooth.id)] }
        var choices = BuildChoices()
        XCTAssertEqual(
            ProfileChange(flags: CLIFlags(["--zoom-plan=mine"]), settings: store.settings).apply(to: &choices),
            []
        )
        XCTAssertEqual(choices.zoomPlanID, "p1")
        XCTAssertEqual(ProfileText.zoomPlanName(choices, store: store), "Mine")
        choices.levelsID = LevelsProfile.standard.id
        XCTAssertEqual(ProfileText.zoomPlanName(choices, store: store), ZoomPlan.standard.name, "as a build takes it")
        choices.levelsID = LevelsProfile.smooth.id
        XCTAssertEqual(
            ProfileChange(flags: CLIFlags(["--zoom-plan=default"]), settings: store.settings).apply(to: &choices),
            []
        )
        XCTAssertEqual(choices.zoomPlanID, "")
    }

    /// A build uses the smooth ones in their place.
    func testAPlanIsFoundThoughTheStoredLevelsAreUnknown() {
        let plans = store.settings.zoomPlans
        addTeardownBlock { [store] in store.update { $0.zoomPlans = plans } }
        store.update { $0.zoomPlans = [ZoomPlan(id: "p1", name: "Mine", levelsID: LevelsProfile.smooth.id)] }
        var choices = BuildChoices()
        choices.levelsID = "gone"
        XCTAssertEqual(
            ProfileChange(flags: CLIFlags(["--zoom-plan=mine"]), settings: store.settings).apply(to: &choices),
            []
        )
        XCTAssertEqual(choices.zoomPlanID, "p1")
    }
}
