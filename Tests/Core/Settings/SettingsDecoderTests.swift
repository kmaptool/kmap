import XCTest

@testable import kmap

final class SettingsDecoderTests: XCTestCase {
    private func data(_ object: [String: Any]) throws -> Data {
        try JSONSerialization.data(withJSONObject: object)
    }

    /// A file of an old version, shortened.
    private let stored = """
        {"outputDirectory":"/Users/x/Garmin/kmap",
         "defaultStyleID":"typ:borrowed",
         "familyIDs":{"child-region":6302,"parent-region":6311},
         "lastProfileID":"A",
         "profiles":[{"id":"A","name":"Handheld","choices":{"styleID":"typ:borrowed",
                      "contourInterval":20,"poiZoomSteps":3}},
                     {"id":"B","name":"Edge 1040","choices":{"styleID":"typ:borrowed"}}],
         "zoomPlans":[{"id":"p","name":"Mine","levelsID":"standard","shifts":{}}]}
        """

    func testACompleteFileIsReadAsItStands() throws {
        var written = Settings.default
        written.outputDirectory = "/somewhere/maps"
        written.javaHeapGB = 12
        var choices = BuildChoices()
        choices.contourInterval = 20
        choices.hiddenFeatures = ["ford", "pipeline"]
        written.profiles = [BuildProfile(id: "p1", name: "Garmin", choices: choices)]
        written.lastProfileID = "p1"

        let decoded = SettingsDecoder.decode(try JSONEncoder().encode(written))?.settings
        XCTAssertEqual(decoded?.outputDirectory, "/somewhere/maps")
        XCTAssertEqual(decoded?.javaHeapGB, 12)
        XCTAssertEqual(decoded?.lastProfileID, "p1")
        XCTAssertEqual(decoded?.profiles.first?.name, "Garmin")
        XCTAssertEqual(decoded?.profiles.first?.choices.contourInterval, 20)
        XCTAssertEqual(decoded?.profiles.first?.choices.hiddenFeatures, ["ford", "pipeline"])
    }

    func testAFileFromAnOlderBuildKeepsWhatItSaysAndTakesTheRestFromTheDefaults() throws {
        // A file of an old version.
        let old = try data([
            "outputDirectory": "/old/maps",
            "keepWorkFiles": true
        ])
        let decoded = try XCTUnwrap(SettingsDecoder.decode(old)).settings
        XCTAssertEqual(decoded.outputDirectory, "/old/maps")
        XCTAssertTrue(decoded.keepWorkFiles)
        // The rest is by default.
        XCTAssertEqual(decoded.defaultStyleID, Settings.default.defaultStyleID)
        XCTAssertEqual(decoded.downloadConnections, Settings.default.downloadConnections)
        XCTAssertEqual(decoded.maxNodesPerTile, Settings.default.maxNodesPerTile)
        XCTAssertTrue(decoded.profiles.isEmpty)
    }

    func testAFileWithAnUnknownFieldIsStillRead() throws {
        // A file of a newer version.
        let ahead = try data(["outputDirectory": "/maps", "somethingFromTheFuture": 7])
        XCTAssertEqual(SettingsDecoder.decode(ahead)?.settings.outputDirectory, "/maps")
    }

    func testRubbishIsRefusedRatherThanReadAsEmptySettings() {
        XCTAssertNil(SettingsDecoder.decode(Data("not json at all".utf8)))
        XCTAssertNil(SettingsDecoder.decode(Data()))
        // Valid JSON, but not a settings file.
        XCTAssertNil(SettingsDecoder.decode(Data("[1, 2, 3]".utf8)))
    }

    func testTheFamilyIDsSurviveAReadTheyAreTheOnlyThingThatCannotBeRegenerated() throws {
        // 2 maps with 1 family id hide each other on a device, and the table cannot be made again.
        var written = Settings.default
        written.familyIDs = ["continent/region-a": 6300, "continent/region-b": 6301]
        let decoded = SettingsDecoder.decode(try JSONEncoder().encode(written))?.settings
        XCTAssertEqual(decoded?.familyIDs["continent/region-a"], 6300)
        XCTAssertEqual(decoded?.familyIDs["continent/region-b"], 6301)

        // Also where some fields are not readable.
        let partial = try data(["familyIDs": ["continent/region-a": 6300]])
        XCTAssertEqual(SettingsDecoder.decode(partial)?.settings.familyIDs["continent/region-a"], 6300)
    }

    func testTheOldTileDefaultIsLiftedToTheNewOne() throws {
        // 3.5 million was the default of old versions and not a choice of the user.
        var stored = Settings.default
        stored.maxNodesPerTile = 3_500_000
        XCTAssertEqual(
            SettingsDecoder.migrated(stored).maxNodesPerTile,
            Settings.default.maxNodesPerTile
        )
        XCTAssertEqual(
            SettingsDecoder.decode(try JSONEncoder().encode(stored))?.settings.maxNodesPerTile,
            Settings.default.maxNodesPerTile
        )
    }

    func testAValueTheUserActuallyChoseIsLeftAlone() throws {
        for chosen in [400_000, 800_000, 1_200_000, 1_600_000, 2_400_000, 5_000_000] {
            var stored = Settings.default
            stored.maxNodesPerTile = chosen
            XCTAssertEqual(SettingsDecoder.migrated(stored).maxNodesPerTile, chosen)
        }
    }

    func testMigratingTwiceChangesNothingFurther() {
        var stored = Settings.default
        stored.maxNodesPerTile = 3_500_000
        let once = SettingsDecoder.migrated(stored)
        XCTAssertEqual(SettingsDecoder.migrated(once).maxNodesPerTile, once.maxNodesPerTile)
    }

    func testOneUnreadableFieldCostsOnlyThatField() throws {
        let settings = try XCTUnwrap(
            SettingsDecoder.decode(Data(stored.utf8))?.settings,
            "the file should still be readable"
        )
        XCTAssertEqual(settings.profiles.map(\.name), ["Handheld", "Edge 1040"])
        XCTAssertEqual(settings.familyIDs.count, 2)
        XCTAssertEqual(settings.defaultStyleID, "typ:borrowed")
        XCTAssertEqual(settings.outputDirectory, "/Users/x/Garmin/kmap")
        XCTAssertEqual(settings.lastProfileID, "A")
        XCTAssertEqual(settings.profiles.first?.choices.contourInterval, 20)
    }

    /// A shift cannot become a window without a style.
    func testAPlanWrittenInAnOlderShapeStillReads() throws {
        let plan = try JSONDecoder().decode(
            ZoomPlan.self,
            from: Data(#"{"id":"p","name":"Mine","levelsID":"standard","shifts":{}}"#.utf8)
        )
        XCTAssertEqual(plan.name, "Mine")
        XCTAssertEqual(plan.levelsID, "standard")
        XCTAssertFalse(plan.movesAnything)
    }

    func testAFieldOfTheWrongTypeIsDroppedAlone() throws {
        let broken = """
            {"outputDirectory":"/Users/x/Garmin/kmap","downloadConnections":"lots",
             "profiles":[{"id":"A","name":"Kept","choices":{}}]}
            """
        let settings = try XCTUnwrap(SettingsDecoder.decode(Data(broken.utf8))).settings
        XCTAssertEqual(settings.profiles.map(\.name), ["Kept"])
        XCTAssertEqual(settings.outputDirectory, "/Users/x/Garmin/kmap")
        XCTAssertEqual(
            settings.downloadConnections,
            Settings.default.downloadConnections,
            "back to the default"
        )
    }

    func testAnEntryThatDoesNotReadIsDroppedAlone() throws {
        let broken = """
            {"profiles":[{"id":"A","name":"Kept","choices":{}},{"name":"No id","choices":{}},
                         {"id":"C","name":null,"choices":{}},{"id":"D","name":"Kept too","choices":{}}],
             "familyIDs":{"region-a":6300,"region-b":"6301","region-c":6302}}
            """
        let read = try XCTUnwrap(SettingsDecoder.decode(Data(broken.utf8)))
        XCTAssertFalse(read.isWhole)
        XCTAssertEqual(read.settings.profiles.map(\.id), ["A", "D"])
        XCTAssertEqual(read.settings.familyIDs, ["region-a": 6300, "region-c": 6302])
        XCTAssertEqual(SettingsDecoder.decode(Data(stored.utf8))?.isWhole, true, "an older file is not a damaged one")
    }

    func testRubbishReadsAsNothing() {
        XCTAssertNil(SettingsDecoder.decode(Data("not json at all".utf8)))
    }
}
