import XCTest

@testable import kmap

final class RecipeChoicesTests: XCTestCase {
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
        choices.descriptions = DescriptionCarrier.inName.rawValue
        choices.customPOIs = true
        choices.hiddenFeatures = ["benches", "ford"]
        choices.splitMode = "custom"
        choices.parts = 3
        choices.format = OutputFormat.both.rawValue
        choices.productName = "Lorem Ipsum Map"

        var map = recipe()
        RecipeChoices.apply(choices, to: &map, style: style, regionCodePage: 1252, plans: ZoomPlan.builtins)
        XCTAssertEqual(RecipeChoices.of(map), choices)
    }

    func testWhatBelongsToTheMapIsLeftWhereItIs() {
        // 2 maps with 1 family id hide each other on the device.
        var map = recipe()
        map.familyID = 6377
        RecipeChoices.apply(BuildChoices(), to: &map, style: style, regionCodePage: 1252, plans: ZoomPlan.builtins)

        XCTAssertEqual(map.familyID, 6377)
        XCTAssertEqual(map.region.id, "continent/inland-region")
        XCTAssertEqual(map.outputDirectory.path, "/maps")
    }

    func testAProfileThatLeavesTheCodePageOpenTakesTheRegionsOwn() {
        var choices = BuildChoices()
        choices.codePage = 0

        var cyrillic = recipe()
        RecipeChoices.apply(choices, to: &cyrillic, style: style, regionCodePage: 1251, plans: ZoomPlan.builtins)
        XCTAssertEqual(cyrillic.codePage, 1251)

        var western = recipe()
        RecipeChoices.apply(choices, to: &western, style: style, regionCodePage: 1252, plans: ZoomPlan.builtins)
        XCTAssertEqual(western.codePage, 1252)

        XCTAssertTrue(
            RecipeChoices.match(
                cyrillic,
                choices,
                regionCodePage: 1251,
                askedStyleID: "plain",
                plans: ZoomPlan.builtins
            )
        )
        XCTAssertTrue(
            RecipeChoices.match(western, choices, regionCodePage: 1252, askedStyleID: "plain", plans: ZoomPlan.builtins)
        )
    }

    func testHiddenFeaturesInAnyOrderAreTheSameChoice() {
        // The recipe holds a set.
        var choices = BuildChoices()
        choices.hiddenFeatures = [
            "power-tower", "barriers-fence", "amenity-public_building",
            "barriers-fence"
        ]

        var map = recipe()
        RecipeChoices.apply(choices, to: &map, style: style, regionCodePage: 1252, plans: ZoomPlan.builtins)
        XCTAssertTrue(
            RecipeChoices.match(map, choices, regionCodePage: 1252, askedStyleID: "plain", plans: ZoomPlan.builtins)
        )
    }

    func testAStyleThatIsNotThereIsNotAChange() {
        var choices = BuildChoices()
        choices.styleID = "typ:borrowed"

        var map = recipe()
        RecipeChoices.apply(choices, to: &map, style: nil, regionCodePage: 1252, plans: ZoomPlan.builtins)
        XCTAssertEqual(map.style.id, "plain", "the stand-in stays")
        XCTAssertTrue(
            RecipeChoices.match(
                map,
                choices,
                regionCodePage: 1252,
                askedStyleID: "typ:borrowed",
                plans: ZoomPlan.builtins
            )
        )
    }

    func testAnEditedFormReadsAsEditedAndTheProfileIsUntouched() {
        let profile = BuildProfile(name: "Garmin 67", choices: BuildChoices())
        var map = recipe()
        RecipeChoices.apply(profile.choices, to: &map, style: style, regionCodePage: 1252, plans: ZoomPlan.builtins)
        XCTAssertTrue(
            RecipeChoices.match(
                map,
                profile.choices,
                regionCodePage: 1252,
                askedStyleID: "plain",
                plans: ZoomPlan.builtins
            )
        )

        map.contourInterval = 50
        XCTAssertFalse(
            RecipeChoices.match(
                map,
                profile.choices,
                regionCodePage: 1252,
                askedStyleID: "plain",
                plans: ZoomPlan.builtins
            )
        )
        XCTAssertEqual(
            profile.choices.contourInterval,
            10,
            "a change on the build form must not reach the profile"
        )
    }

    func testTheRecipeCarriesTheChosenPlan() {
        let settings = SettingsStore()
        var mine = ZoomPlan(id: "mine", name: "Mine", levelsID: LevelsProfile.smooth.id)
        mine.setWindow(.init(finest: 1, coarsest: 3), for: ZoomFamily.all.first(where: { $0.id == "woodland" })!)
        let saved = ZoomPlanStore(settings).copy(mine, named: "Wiring test")
        defer { ZoomPlanStore(settings).delete(saved.id) }

        var choices = BuildChoices()
        choices.levelsID = LevelsProfile.smooth.id
        choices.zoomPlanID = saved.id

        var recipe = recipe()
        RecipeChoices.apply(choices, to: &recipe, style: nil, regionCodePage: 0, plans: ZoomPlanStore(settings).all)
        XCTAssertEqual(recipe.zoomPlan.id, saved.id)
        XCTAssertEqual(recipe.zoomPlan.window(ZoomFamily.all.first(where: { $0.id == "woodland" })!)?.rungs, 1...3)

        ZoomPlanStore(settings).delete(saved.id)
        RecipeChoices.apply(choices, to: &recipe, style: nil, regionCodePage: 0, plans: ZoomPlanStore(settings).all)
        XCTAssertTrue(recipe.zoomPlan.isBuiltin)
    }

    /// Nothing was changed on the screen.
    func testAValueThatIsNotThereAnyMoreIsNotAChange() {
        var gone = BuildChoices()
        gone.zoomPlanID = "deleted"
        var older = BuildChoices()
        older.format = "?"
        older.levelsID = "?"
        older.labelLanguageID = "?"
        var counted = BuildChoices()
        counted.parts = 3
        for choices in [gone, older, counted] {
            var map = recipe()
            RecipeChoices.apply(choices, to: &map, style: style, regionCodePage: 1252, plans: ZoomPlan.builtins)
            func isAsApplied() -> Bool {
                RecipeChoices.match(
                    map,
                    choices,
                    regionCodePage: 1252,
                    askedStyleID: choices.styleID,
                    plans: ZoomPlan.builtins
                )
            }
            XCTAssertTrue(isAsApplied())
            let asked = "typ:other", plans = ZoomPlan.builtins
            XCTAssertFalse(
                RecipeChoices.match(map, choices, regionCodePage: 1252, askedStyleID: asked, plans: plans)
            )
            map.routable.toggle()
            XCTAssertFalse(isAsApplied())
        }
    }
}
