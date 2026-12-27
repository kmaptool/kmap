import XCTest

@testable import kmap

/// An entry is an exact line: one that has changed hides nothing.
final class HideableGeneratorTests: XCTestCase {
    private func catalogue(_ points: String) -> String {
        HideableGenerator.catalogue(fromPoints: points).text
    }

    private func entries(_ points: String) -> [String] {
        catalogue(points).split(separator: "\n").filter { $0.hasPrefix("[") }.map(String.init)
    }

    private func rules(_ points: String) -> [String] {
        catalogue(points).split(separator: "\n").filter { $0.hasPrefix("points: ") }.map(String.init)
    }

    func testATypedRuleBecomesAnEntry() {
        let made = catalogue("amenity=cafe [0x2a0e resolution 24]\n")
        XCTAssertTrue(made.contains("@@ Amenities"))
        XCTAssertTrue(made.contains("[amenity-cafe] Cafe"))
        XCTAssertTrue(made.contains("tag: amenity=cafe"))
        XCTAssertTrue(made.contains("points: amenity=cafe [0x2a0e resolution 24]"))
    }

    /// A stop is a platform as often as a bus stop, with the same icon.
    func testAPlatformIsHiddenWithWhatItIsDrawnAs() {
        let platform = "public_transport=platform & (mkgmap:line2poi!=true | a=b) [0x2f17 resolution 24]"
        let track = "(railway=platform | (public_transport=platform & railway=*)) & (a=b) [0x2f08 resolution 23]"
        let points =
            "railway=halt [0x2f08 resolution 23]\n\(track)\nhighway=bus_stop [0x2f17 resolution 24]\n\(platform)"
        XCTAssertEqual(entries(points), ["[highway-bus_stop] Bus stop", "[railway-halt] Halt"])
        XCTAssertEqual(
            rules(points),
            ["highway=bus_stop [0x2f17 resolution 24]", platform, "railway=halt [0x2f08 resolution 23]", track]
                .map { "points: \($0)" }
        )
        XCTAssertEqual(entries("(leisure=a | amenity=a) & b=c [0x2d09 resolution 24]"), [], "no entry of its own")
    }

    func testSeveralRulesForOneValueAllRideUnderOneEntry() {
        let made = catalogue(
            """
            amenity=fuel [0x2f01 resolution 24]
            amenity=fuel & fuel:diesel=yes [0x2f16 resolution 23]
            """
        )
        XCTAssertEqual(
            entries(
                made.isEmpty
                    ? ""
                    : """
                    amenity=fuel [0x2f01 resolution 24]
                    amenity=fuel & fuel:diesel=yes [0x2f16 resolution 23]
                    """
            ).count,
            1
        )
        XCTAssertEqual(
            rules(
                """
                amenity=fuel [0x2f01 resolution 24]
                amenity=fuel & fuel:diesel=yes [0x2f16 resolution 23]
                """
            ).count,
            2
        )
    }

    func testAValueWithAColonKeepsItInTheTagAndLosesItInTheIdentifier() {
        let made = catalogue("natural=cave:entrance [0x6601 resolution 24]\n")
        XCTAssertTrue(made.contains("[natural-cave-entrance]"))
        XCTAssertTrue(made.contains("tag: natural=cave:entrance"))
    }

    func testEntriesComeOutInOrderOfTheirValue() {
        let made = entries(
            """
            amenity=zoo [0x1 resolution 24]
            amenity=bank [0x2 resolution 24]
            amenity=cafe [0x3 resolution 24]
            """
        )
        XCTAssertEqual(made, ["[amenity-bank] Bank", "[amenity-cafe] Cafe", "[amenity-zoo] Zoo"])
    }

    func testCategoriesComeOutInTheOrderTheCatalogueDeclares() {
        let made = catalogue(
            """
            shop=bakery [0x1 resolution 24]
            amenity=cafe [0x2 resolution 24]
            """
        )
        let amenities = made.range(of: "@@ Amenities")!
        let shops = made.range(of: "@@ Shops")!
        XCTAssertLessThan(amenities.lowerBound, shops.lowerBound)
    }

    func testACommentAndAnEmptyLineAreNotRules() {
        XCTAssertTrue(entries("# amenity=cafe [0x1 resolution 24]\n\n   \n").isEmpty)
    }

    func testARuleWithNoTypeIsNotOffered() {
        XCTAssertTrue(entries("amenity=cafe {set foo=bar}\n").isEmpty)
    }

    /// The half left behind would have no condition.
    func testAConditionThatContinuesIsNotOffered() {
        XCTAssertTrue(entries("amenity=cafe |\n").isEmpty)
    }

    func testARuleThatSetsTagsIsNotOffered() {
        XCTAssertTrue(entries("amenity=cafe {set cuisine=x} [0x1 resolution 24]\n").isEmpty)
        XCTAssertTrue(entries("amenity=cafe {add mkgmap:foo=1} [0x1 resolution 24]\n").isEmpty)
    }

    func testARuleThatOnlyRenamesIsStillOffered() {
        XCTAssertEqual(entries("amenity=prison [0x1 resolution 24 default_name 'Prison']\n").count, 1)
        XCTAssertEqual(entries("natural=peak {name '${ele}'} [0x1 resolution 24]\n").count, 1)
    }

    func testAKeyNoCategoryClaimsIsNotOffered() {
        XCTAssertTrue(entries("boundary=administrative [0x1 resolution 24]\n").isEmpty)
    }

    /// The map would have no settlement names.
    func testPlacesAreNeverOffered() {
        XCTAssertTrue(entries("place=town [0x1 resolution 24]\n").isEmpty)
        XCTAssertTrue(HideableGenerator.protectedKeys.contains("place"))
    }

    func testEveryShippedEntryHasARussianName() {
        let missing = HideableFeatures.all
            .filter { HideableNames.features[$0.id] == nil }
            .map(\.id)
        XCTAssertTrue(missing.isEmpty, "no Russian for: \(missing.joined(separator: ", "))")
    }

    func testEveryShippedCategoryHasARussianName() {
        let missing = Set(HideableFeatures.all.map(\.category))
            .filter { HideableNames.categories[$0] == nil }
        XCTAssertTrue(missing.isEmpty, "no Russian for: \(missing.joined(separator: ", "))")
    }

    func testNothingIsTranslatedThatIsNoLongerOffered() {
        let known = Set(HideableFeatures.all.map(\.id))
        let stale = HideableNames.features.keys.filter { !known.contains($0) }
        XCTAssertTrue(stale.isEmpty, "translated but gone: \(stale.sorted().joined(separator: ", "))")
    }
}
