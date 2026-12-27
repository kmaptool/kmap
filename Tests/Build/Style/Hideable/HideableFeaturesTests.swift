import XCTest

@testable import kmap

final class HideableFeaturesTests: XCTestCase {
    func testTheShippedCatalogueParsesIntoRealEntries() {
        XCTAssertGreaterThan(HideableFeatures.all.count, 10)
        for feature in HideableFeatures.all {
            XCTAssertFalse(feature.id.isEmpty)
            XCTAssertFalse(feature.name.isEmpty, feature.id)
            XCTAssertFalse(feature.category.isEmpty, feature.id)
            XCTAssertFalse(feature.substitutions.isEmpty, feature.id)
        }
    }

    func testEveryIdIsUniqueOrOneOfThemCannotBeReached() {
        var seen = Set<String>()
        for feature in HideableFeatures.all {
            XCTAssertTrue(seen.insert(feature.id).inserted, "\(feature.id) appears twice")
        }
    }

    func testEverySubstitutionActuallyChangesSomething() {
        for feature in HideableFeatures.all {
            for substitution in feature.substitutions {
                XCTAssertNotEqual(substitution.old, substitution.new, feature.id)
                XCTAssertFalse(substitution.old.isEmpty, feature.id)
                XCTAssertFalse(substitution.file.isEmpty, feature.id)
            }
        }
    }

    func testHidingKeepsTheActionsAndDropsOnlyTheGarminType() {
        for feature in HideableFeatures.all where feature.id.hasPrefix("barriers-") {
            for substitution in feature.substitutions {
                XCTAssertTrue(substitution.old.contains("[0x"), feature.id)
                XCTAssertFalse(substitution.new.contains("[0x"), feature.id)
                XCTAssertTrue(substitution.new.contains("{add name="), feature.id)
                XCTAssertTrue(substitution.new.contains("kmap: hidden"), feature.id)
            }
        }
    }

    /// `shop=* & name=*` would draw a generic shop, and a `cuisine` rule food.
    func testTheGeneratedEntriesStopTheObjectWhereItsRuleStood() {
        let curatedIDs = Set(HideableFeatures.all.prefix(4).map(\.id))
        for feature in HideableFeatures.all where !curatedIDs.contains(feature.id) {
            for substitution in feature.substitutions {
                XCTAssertFalse(substitution.new.contains("[0x"), feature.id)
                XCTAssertEqual(
                    substitution.new.contains("delete cuisine"),
                    !feature.id.hasPrefix("internet_access-"),
                    feature.id
                )
                XCTAssertTrue(substitution.new.hasSuffix("# kmap: hidden"), feature.id)
                let condition = substitution.old.components(separatedBy: " [0x")[0]
                    .components(separatedBy: "{")[0].trimmingCharacters(in: .whitespaces)
                let last = substitution.new.components(separatedBy: "\n").last
                XCTAssertEqual(last?.hasPrefix(condition), true, feature.id)
            }
        }
    }

    func testTheBarrierChoicesAreTheOnesSettingsAlreadyHold() {
        // They are in the settings file, and a renamed one is hidden no more.
        let ids = HideableFeatures.all.map(\.id)
        for id in ["barriers-fence", "barriers-minor", "barriers-path", "barriers-other"] {
            XCTAssertTrue(ids.contains(id), "\(id) has gone from the catalogue")
            XCTAssertNotNil(HideableFeatures.feature(id: id))
        }
        XCTAssertNil(HideableFeatures.feature(id: "no-such-feature"))
    }

    func testTheFourBarrierRulesCoverEveryBarrierBetweenThem() {
        let byContext = [
            "barriers-fence": "kmap:on=fence",
            "barriers-minor": "kmap:on=minor",
            "barriers-path": "kmap:on=path"
        ]
        for (id, condition) in byContext {
            let rule = HideableFeatures.feature(id: id)!.substitutions[0].old
            XCTAssertTrue(rule.contains(condition), id)
        }
        let other = HideableFeatures.feature(id: "barriers-other")!.substitutions[0].old
        for context in ["path", "minor", "fence"] {
            XCTAssertTrue(other.contains("kmap:on!=\(context)"), context)
        }
    }

    func testTheBarrierHidesNameTheLinesTheSplitWrites() throws {
        let dir = URL(fileURLWithPath: NSTemporaryDirectory())
            .appendingPathComponent("barriers-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        addTeardownBlock { try? FileManager.default.removeItem(at: dir) }
        try FileTools.write(
            """
            barrier=bollard | barrier=bus_trap | barrier=gate | barrier=block | barrier=cycle_barrier |
                barrier=stile | barrier=kissing_gate | barrier=lift_gate | barrier=swing_gate
                {add name='${barrier|subst:"_=> "}'} [0x3200 resolution 24]
            """,
            to: dir.appendingPathComponent("points")
        )
        try BarrierSplitPass().apply(to: RuleFiles(directory: dir), log: Log())
        let points = try String(contentsOf: dir.appendingPathComponent("points"), encoding: .utf8)
        for feature in HideableFeatures.all where feature.id.hasPrefix("barriers-") {
            XCTAssertEqual(feature.substitutions.count, BarrierRules.groups.count, feature.id)
            for substitution in feature.substitutions {
                XCTAssertTrue(points.contains(substitution.old), "\(feature.id): \(substitution.old)")
            }
        }
        XCTAssertTrue(points.contains("[0x3201 resolution 24]"), "the boom's own number")
        XCTAssertTrue(points.contains("[0x3202 resolution 24]"), "the bollard's own number")
    }

    /// The custom POI file has no barriers, and a school behind a fence is a school.
    func testHidingABarrierHidesNoPointOfTheCustomPOIFile() {
        for feature in HideableFeatures.all where feature.id.hasPrefix("barriers-") {
            XCTAssertEqual(feature.tags, [], feature.id)
        }
    }

    func testTheCategoriesAreInCatalogueOrderWithTheCuratedOnesFirst() {
        let categories = HideableFeatures.categories
        XCTAssertEqual(categories.first, "Barriers and gates")
        XCTAssertEqual(Set(categories).count, categories.count, "a category is listed twice")
        XCTAssertEqual(Set(categories), Set(HideableFeatures.all.map(\.category)))
    }

    func testTwoEntriesAreTheSameEntryWhenTheirIdsMatch() {
        let a = HideableFeatures.feature(id: "barriers-fence")
        XCTAssertEqual(a, HideableFeatures.feature(id: "barriers-fence"))
        XCTAssertNotEqual(a, HideableFeatures.feature(id: "barriers-path"))
    }
}
