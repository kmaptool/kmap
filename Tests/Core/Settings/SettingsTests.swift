import XCTest

@testable import kmap

/// Reading the settings file, including ones written by older builds.
///
/// Swift's synthesized decoder throws on a missing key even where the property has a
/// default, so an added field would make every existing file undecodable.
final class SettingsTests: XCTestCase {
    private func data(_ object: [String: Any]) throws -> Data {
        try JSONSerialization.data(withJSONObject: object)
    }

    func testACompleteFileIsReadAsItStands() throws {
        var written = Settings.default
        written.outputDirectory = "/somewhere/maps"
        written.javaHeapGB = 12
        var choices = BuildChoices()
        choices.contourInterval = 20
        choices.hiddenFeatures = ["ford", "pipeline"]
        written.profiles = [BuildProfile(id: "p1", name: "Garmin", choices: choices)]
        written.lastProfileID = "p1"

        let decoded = SettingsFile.decode(try JSONEncoder().encode(written))?.settings
        XCTAssertEqual(decoded?.outputDirectory, "/somewhere/maps")
        XCTAssertEqual(decoded?.javaHeapGB, 12)
        XCTAssertEqual(decoded?.lastProfileID, "p1")
        XCTAssertEqual(decoded?.profiles.first?.name, "Garmin")
        XCTAssertEqual(decoded?.profiles.first?.choices.contourInterval, 20)
        XCTAssertEqual(decoded?.profiles.first?.choices.hiddenFeatures, ["ford", "pipeline"])
    }

    func testAFileFromAnOlderBuildKeepsWhatItSaysAndTakesTheRestFromTheDefaults() throws {
        // What a file written before half these fields existed looks like.
        let old = try data([
            "outputDirectory": "/old/maps",
            "keepWorkFiles": true
        ])
        let decoded = try XCTUnwrap(SettingsFile.decode(old)).settings
        XCTAssertEqual(decoded.outputDirectory, "/old/maps")
        XCTAssertTrue(decoded.keepWorkFiles)
        // Everything it does not mention comes from the defaults, not from zero.
        XCTAssertEqual(decoded.defaultStyleID, Settings.default.defaultStyleID)
        XCTAssertEqual(decoded.downloadConnections, Settings.default.downloadConnections)
        XCTAssertEqual(decoded.maxNodesPerTile, Settings.default.maxNodesPerTile)
        // It names no profiles, so none are decoded.
        XCTAssertTrue(decoded.profiles.isEmpty)
    }

    func testAFileWithAnUnknownFieldIsStillRead() throws {
        // Downgrading after a build that stored something this version knows nothing about.
        let ahead = try data(["outputDirectory": "/maps", "somethingFromTheFuture": 7])
        XCTAssertEqual(SettingsFile.decode(ahead)?.settings.outputDirectory, "/maps")
    }

    func testRubbishIsRefusedRatherThanReadAsEmptySettings() {
        XCTAssertNil(SettingsFile.decode(Data("not json at all".utf8)))
        XCTAssertNil(SettingsFile.decode(Data()))
        // A JSON array is valid JSON and not a settings file.
        XCTAssertNil(SettingsFile.decode(Data("[1, 2, 3]".utf8)))
    }

    func testTheFamilyIDsSurviveAReadTheyAreTheOnlyThingThatCannotBeRegenerated() throws {
        // Two maps sharing a family id hide each other on the receiver, and the table
        // cannot be regenerated from anything else.
        var written = Settings.default
        written.familyIDs = ["continent/region-a": 6300, "continent/region-b": 6301]
        let decoded = SettingsFile.decode(try JSONEncoder().encode(written))?.settings
        XCTAssertEqual(decoded?.familyIDs["continent/region-a"], 6300)
        XCTAssertEqual(decoded?.familyIDs["continent/region-b"], 6301)

        // Also through the tolerant path, which is the one an older file takes.
        let partial = try data(["familyIDs": ["continent/region-a": 6300]])
        XCTAssertEqual(SettingsFile.decode(partial)?.settings.familyIDs["continent/region-a"], 6300)
    }

    // MARK: The tile-size migration

    func testTheOldTileDefaultIsLiftedToTheNewOne() throws {
        // 3.5 million was a former default and was never offered on the settings screen,
        // so a stored file carrying it carries no decision.
        var stored = Settings.default
        stored.maxNodesPerTile = 3_500_000
        XCTAssertEqual(
            SettingsFile.migrated(stored).maxNodesPerTile,
            Settings.default.maxNodesPerTile
        )
        XCTAssertEqual(
            SettingsFile.decode(try JSONEncoder().encode(stored))?.settings.maxNodesPerTile,
            Settings.default.maxNodesPerTile
        )
    }

    func testAValueTheUserActuallyChoseIsLeftAlone() throws {
        for chosen in [400_000, 800_000, 1_200_000, 1_600_000, 2_400_000, 5_000_000] {
            var stored = Settings.default
            stored.maxNodesPerTile = chosen
            XCTAssertEqual(SettingsFile.migrated(stored).maxNodesPerTile, chosen)
        }
    }

    func testMigratingTwiceChangesNothingFurther() {
        var stored = Settings.default
        stored.maxNodesPerTile = 3_500_000
        let once = SettingsFile.migrated(stored)
        XCTAssertEqual(SettingsFile.migrated(once).maxNodesPerTile, once.maxNodesPerTile)
    }

    // MARK: Derived values

    func testTheHeapIsExplicitWhenSetAndSensibleWhenNot() {
        var settings = Settings.default
        settings.javaHeapGB = 12
        XCTAssertEqual(settings.resolvedHeapGB, 12)
        settings.javaHeapGB = 0
        // Half of physical memory, never below 2 GB and never above 24.
        XCTAssertGreaterThanOrEqual(settings.resolvedHeapGB, 2)
        XCTAssertLessThanOrEqual(settings.resolvedHeapGB, 24)
    }

    func testAnEmptyWorkFolderMeansTheDefaultRatherThanTheRootOfTheDisk() {
        var settings = Settings.default
        settings.workDirectory = ""
        XCTAssertEqual(settings.workURL, Paths.work)
        settings.workDirectory = "~/scratch"
        XCTAssertFalse(settings.workURL.path.hasPrefix("~"))
        XCTAssertTrue(settings.workURL.path.hasSuffix("/scratch"))
    }
}
