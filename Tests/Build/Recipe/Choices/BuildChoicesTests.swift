import XCTest

@testable import kmap

final class BuildChoicesTests: XCTestCase {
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

    func testAPlanIsTakenOnlyForItsLevels() {
        let mine = ZoomPlan(id: "p1", name: "Mine", levelsID: LevelsProfile.smooth.id)
        var choices = BuildChoices()
        XCTAssertEqual(choices.zoomPlan(among: [mine]), .asMeasured)
        choices.zoomPlanID = "p1"
        XCTAssertEqual(choices.zoomPlan(among: [mine]), mine)
        XCTAssertEqual(choices.zoomPlan(among: []), .asMeasured, "deleted")
        choices.levelsID = LevelsProfile.standard.id
        XCTAssertEqual(choices.zoomPlan(among: [mine]), .standard)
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
        RecipeChoices.apply(choices, to: &map, style: style, regionCodePage: 1252, plans: ZoomPlan.builtins)
        XCTAssertEqual(map.productName, "Lorem Ipsum Map")
        XCTAssertEqual(RecipeChoices.of(map).productName, "Lorem Ipsum Map")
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
        ProfileStore.addFirstIfNone(to: &settings)
        XCTAssertEqual(settings.profiles.first?.choices.demSources, "copernicus1,copernicus3")
        let saved = try JSONDecoder().decode(BuildChoices.self, from: Data(#"{"demSources": "view1,view3"}"#.utf8))
        XCTAssertEqual(saved.demSources, "view1,view3")
    }

    func testAnyOverlapInTheFileIsBroughtIntoTheRange() {
        XCTAssertEqual(
            [Int.min, -1, 0, BuildChoices.overlapCeiling, Int.max].map(BuildChoices.sane),
            [0, 0, 0, BuildChoices.overlapCeiling, BuildChoices.overlapCeiling]
        )
        XCTAssertEqual(BuildChoices.sane(BuildChoices.overlapStep + 1), BuildChoices.overlapStep)
    }

    func testTheNumberOfPartsInTheFileIsBroughtIntoTheRange() throws {
        for (parts, read) in [(-1, 1), (3, 3), (4_000_000, SplitMode.mostParts)] {
            let choices = try JSONDecoder().decode(BuildChoices.self, from: Data(#"{"parts": \#(parts)}"#.utf8))
            XCTAssertEqual(choices.parts, read)
        }
    }
}
