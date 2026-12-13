import XCTest

@testable import kmap

final class BuildRequestTests: XCTestCase {
    private let region = Region(
        id: "austria",
        name: "Austria",
        parentID: nil,
        pbfURL: nil,
        bbox: BBox(minLon: 9, minLat: 46, maxLon: 17, maxLat: 49),
        boxes: []
    )

    /// Every choice the opposite of the flags.
    private var opposite: BuildChoices {
        var choices = BuildChoices()
        choices.contours = false
        choices.demLayer = true
        choices.fixSummits = true
        choices.routable = false
        choices.healRoadEnds = false
        choices.searchIndex = false
        choices.splitNameIndex = true
        choices.houseNumbers = true
        choices.generateSea = false
        choices.customPOIs = false
        return choices
    }

    private func request(_ arguments: [String], choices: BuildChoices = BuildChoices()) -> (BuildRequest?, [String]) {
        var asked = BuildOptions(CLIFlags(arguments, valued: BuildOptionNames.valued))
        let store = SettingsStore()
        let catalog = StyleCatalog()
        let request = BuildRequest(&asked, choices: choices, store: store, catalog: catalog)
        return (request, asked.refused)
    }

    func testEveryWrongFlagIsRefusedTogether() {
        let (request, refused) = request(["austria", "--sources=nowhere", "--heap=9999"])
        XCTAssertNil(request)
        XCTAssertEqual(refused.count, 2, "\(refused)")
    }

    func testTheRecipeTakesTheFlagsOverTheProfile() throws {
        var choices = BuildChoices()
        choices.contours = true
        let (made, refused) = request(["austria", "--no-contours", "--interval=50"], choices: choices)
        let request = try XCTUnwrap(made, "\(refused)")
        let recipe = request.recipe(for: [region], in: RegionIndex())
        XCTAssertFalse(recipe.contours)
        XCTAssertEqual(recipe.contourInterval, 50)
        XCTAssertEqual(recipe.routable, choices.routable)
    }

    func testPartsAloneMeanACustomSplit() throws {
        let (made, refused) = request(["austria", "--parts=3"])
        XCTAssertEqual(try XCTUnwrap(made, "\(refused)").choices.splitMode, "custom")
        XCTAssertEqual(request(["austria", "--parts=3", "--split=fit"]).0?.choices.splitMode, "fit")
    }

    func testTheLandOverlapFollowsALowerShapeOne() throws {
        var choices = BuildChoices()
        choices.shapeOverlap = 2048
        choices.landOverlap = 640
        let made = try XCTUnwrap(request(["austria", "--overlap=256"], choices: choices).0)
        XCTAssertEqual(made.choices.shapeOverlap, 256)
        XCTAssertEqual(made.choices.landOverlap, 256)
        let (none, refused) = request(["austria", "--overlap=256", "--land-overlap=512"], choices: choices)
        XCTAssertNil(none)
        XCTAssertTrue(refused[0].hasPrefix("--land-overlap=512 is greater than --overlap=256"), "\(refused)")
    }

    func testTheSourcesOfTheProfileStandWhereNoneAreGiven() throws {
        var choices = BuildChoices()
        choices.demSources = "view3, copernicus1"
        for (line, sources) in [(["austria"], "view3,copernicus1"), (["austria", "--sources=view1"], "view1")] {
            let request = try XCTUnwrap(request(line, choices: choices).0)
            XCTAssertEqual(request.recipe(for: [region], in: RegionIndex()).demSources, sources)
        }
    }

    func testEveryFlagReachesTheRecipe() throws {
        let (made, refused) = request(
            [
                "austria", "--contours", "--interval=25", "--no-dem", "--no-summits", "--sources=view3", "--route",
                "--repair-ends", "--repair-radius=7.5", "--index", "--no-word-index", "--no-house-numbers", "--sea",
                "--custom-pois", "--style=plain", "--levels=standard", "--labels=ru", "--code-page=1251",
                "--theme=night", "--descriptions=street", "--hide=amenity-cafe", "--parts=3", "--format=both",
                "--overlap=512", "--land-overlap=256", "--map-name=Mine", "--family-id=6333", "--max-nodes=900000",
                "--heap=3", "--connections=2", "--memory=5"
            ],
            choices: opposite
        )
        let recipe = try XCTUnwrap(made, "\(refused)").recipe(for: [region], in: RegionIndex())
        XCTAssertTrue(recipe.contours)
        XCTAssertEqual(recipe.contourInterval, 25)
        XCTAssertFalse(recipe.demLayer)
        XCTAssertFalse(recipe.fixSummits)
        XCTAssertEqual(recipe.demSources, "view3")
        XCTAssertTrue(recipe.routable)
        XCTAssertTrue(recipe.healRoadEnds)
        XCTAssertEqual(recipe.healRadius, 7.5)
        XCTAssertTrue(recipe.searchIndex)
        XCTAssertFalse(recipe.splitNameIndex)
        XCTAssertFalse(recipe.houseNumbers)
        XCTAssertTrue(recipe.generateSea)
        XCTAssertTrue(recipe.customPOIs)
        XCTAssertEqual(recipe.style.id, "plain")
        XCTAssertEqual(recipe.levels.id, LevelsProfile.standard.id)
        XCTAssertEqual(recipe.nameTagList, LabelLanguage.russian.tagList)
        XCTAssertEqual(recipe.codePage, 1251)
        XCTAssertEqual(recipe.theme, .night)
        XCTAssertEqual(recipe.descriptions, .street)
        XCTAssertEqual(recipe.hidden, ["amenity-cafe"])
        XCTAssertEqual(recipe.splitMode, .count(3))
        XCTAssertEqual(recipe.format, .both)
        XCTAssertEqual(recipe.shapeOverlap, 512)
        XCTAssertEqual(recipe.landOverlap, 256)
        XCTAssertEqual(recipe.productName, "Mine")
        XCTAssertEqual(recipe.familyID, 6333)
        XCTAssertEqual(recipe.maxNodesPerTile, 900_000)
        XCTAssertEqual(recipe.heapGB, 3)
        XCTAssertEqual(recipe.downloadConnections, 2)
        XCTAssertEqual(made?.memoryGB, 5)
    }

    func testTheSwitchesTurnOffWhatTheProfileHasOn() throws {
        var choices = opposite
        choices.contours = true
        choices.routable = true
        choices.healRoadEnds = true
        choices.searchIndex = true
        choices.generateSea = true
        choices.customPOIs = true
        choices.styleID = "plain"
        let line = [
            "austria", "--no-contours", "--no-route", "--no-repair-ends", "--no-index", "--no-sea", "--no-custom-pois",
            "--lean-index"
        ]
        let recipe = try XCTUnwrap(request(line, choices: choices).0).recipe(for: [region], in: RegionIndex())
        XCTAssertEqual(
            [
                recipe.contours, recipe.routable, recipe.healRoadEnds, recipe.searchIndex, recipe.generateSea,
                recipe.customPOIs, recipe.splitNameIndex
            ],
            Array(repeating: false, count: 7)
        )
        XCTAssertTrue(recipe.demLayer && recipe.houseNumbers, "left alone")
    }

    func testAStoredStyleThatIsGoneIsNamed() {
        var choices = BuildChoices()
        choices.styleID = "typ:gone"
        let (made, refused) = request(["austria"], choices: choices)
        XCTAssertNil(made)
        XCTAssertEqual(refused, ["style not found: typ:gone — see `kmap styles`"])
        XCTAssertNotNil(request(["austria", "--style=plain"], choices: choices).0)
        XCTAssertEqual(request(["austria", "--style=nosuch"], choices: choices).1.count, 1, "said once")
    }

    func testAnUnknownWordIsRefusedAndNamesTheChoices() {
        let refused = request(["austria", "--format=xml"]).1
        XCTAssertEqual(refused, ["--format=xml is not one of img, gmap, both"])
        XCTAssertEqual(request(["austria", "--format=GMAP"]).0?.choices.format, "gmap", "in any case")
    }
}
