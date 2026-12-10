import XCTest

@testable import kmap

final class SheetRuleTextTests: XCTestCase {
    private let finest = GarminGrid.fullResolution

    func testEachAlternativeGoesToTheCodeSeenDrawingItTheWidestClaimLast() throws {
        let rule = try line("highway=track | highway=service | highway=path [0x0a resolution 22]")
        let out = SheetRuleText.splitRule(
            rule,
            ranked: [
                claim(0x16, tags: ["highway=path": 50]),
                claim(0x0a, tags: ["highway=track": 20, "highway=service": 10])
            ]
        )
        XCTAssertEqual(
            out,
            [
                "@@ lines", "- highway=track | highway=service | highway=path [0x0a resolution 22]",
                "+ (highway=path) [0x16 resolution 22]", "+ (highway=track | highway=service) [0x0a resolution 22]"
            ]
        )
    }

    func testCodesTakingAsManyAlternativesGoTheHigherCodeFirst() throws {
        let rule = try line("highway=track | highway=path [0x0a resolution 22]")
        let out = SheetRuleText.splitRule(
            rule,
            ranked: [claim(0x0a, tags: ["highway=track": 20]), claim(0x16, tags: ["highway=path": 10])]
        )
        XCTAssertEqual(
            out,
            [
                "@@ lines", "- highway=track | highway=path [0x0a resolution 22]",
                "+ (highway=path) [0x16 resolution 22]", "+ (highway=track) [0x0a resolution 22]"
            ]
        )
    }

    func testAnAlternativeSeenTooLittleStaysWithTheStrongestSoNothingSplits() throws {
        let rule = try line("highway=track | highway=path [0x0a resolution 22]")
        let few = DeriveThresholds.fewestWitnesses - 1
        let out = SheetRuleText.splitRule(
            rule,
            ranked: [claim(0x0a, tags: ["highway=track": 20]), claim(0x16, tags: ["highway=path": few])]
        )
        XCTAssertNil(out)
    }

    func testAFamilyRuleGivesEachDedicatedTagARuleAboveIt() throws {
        let rule = try line("shop=* & name=* [0x2e02 resolution 24]", file: "points")
        let out = SheetRuleText.splitRule(
            rule,
            ranked: [
                claim(0x2e02, tags: ["shop=bakery": 2, "shop=florist": 40]),
                claim(0x2e05, tags: ["shop=bakery": DeriveThresholds.fewestOutright])
            ]
        )
        XCTAssertEqual(
            out,
            [
                "@@ points", "- shop=* & name=* [0x2e02 resolution 24]",
                "+ shop=bakery & name=* [0x2e05 resolution 24]", "+ shop=* & name=* [0x2e02 resolution 24]"
            ]
        )
    }

    func testAFamilyRuleWithNoDedicatedTagIsNotSplit() throws {
        let rule = try line("shop=* & name=* [0x2e02 resolution 24]", file: "points")
        let out = SheetRuleText.splitRule(
            rule,
            ranked: [claim(0x2e02, tags: ["shop=bakery": 40]), claim(0x2e05, tags: ["shop=bakery": 10])]
        )
        XCTAssertNil(out)
    }

    func testTheStrokesComeBeforeTheRuleThatClosesTheChain() throws {
        let rule = try line("highway=track [0x0a resolution 22]")
        XCTAssertEqual(
            SheetRuleText.keeping(rule, under: ["highway=track [0x10e0b resolution 18-20 continue]"]),
            ["+ highway=track [0x10e0b resolution 18-20 continue]", "+ highway=track [0x0a resolution 22]"]
        )
    }

    func testTheClosingRuleIsPinnedToTheZoomsItsCodeOwns() throws {
        let rule = try line("highway=track [0x0a resolution 20]")
        let lines = [rule.text]
        // Every stroke stops by the rule's finest zoom: the band runs to the finest.
        XCTAssertEqual(
            SheetRuleText.closing(lines, of: rule, owning: [21: 5, 22: 5], under: ["x [0x10e0b resolution 18-20]"]),
            ["highway=track [0x0a resolution 21-\(finest)]"]
        )
        // A stroke reaching past it keeps the band to where the rule drew.
        XCTAssertEqual(
            SheetRuleText.closing(lines, of: rule, owning: [21: 5, 22: 5], under: ["x [0x10e0b resolution 18-23]"]),
            ["highway=track [0x0a resolution 21-22]"]
        )
    }

    func testTheClosingRuleIsLeftAloneWithoutStrokesOnARoadOrPastItsZooms() throws {
        let rule = try line("highway=track [0x0a resolution 23]")
        XCTAssertEqual(SheetRuleText.closing([rule.text], of: rule, owning: [21: 5], under: []), [rule.text])
        XCTAssertEqual(
            SheetRuleText.closing([rule.text], of: rule, owning: [21: 5, 22: 5], under: ["x [0x01 resolution 18-23]"]),
            [rule.text]
        )
        let road = try line("highway=track & road_class=1 [0x0a resolution 20]")
        XCTAssertEqual(
            SheetRuleText.closing([road.text], of: road, owning: [21: 5], under: ["x [0x01 resolution 18-20]"]),
            [road.text]
        )
    }

    func testAStrokeIsPinnedToTheBandItsCodeWasSeenAt() throws {
        let rule = try line("highway=track [0x0a resolution 22]")
        let layered = rule.layered(to: 0x10e0b)
        XCTAssertEqual(SheetRuleText.banded(rule, to: 0x10e0b, resolutions: [:]), layered)
        XCTAssertTrue(SheetRuleText.banded(rule, to: 0x10e0b, resolutions: [18: 3, 20: 4]).contains("resolution 18-20"))
        XCTAssertTrue(
            SheetRuleText.banded(rule, to: 0x10e0b, resolutions: [18: 3, 20: 4], toFinest: true)
                .contains("resolution 18-\(finest)")
        )
    }

    func testABareResolutionHasNoBandTop() {
        XCTAssertEqual(SheetRuleText.bandTops(["a [0x01 resolution 18-20]", "b [0x02 resolution 19-21]"]), [20, 21])
        XCTAssertNil(SheetRuleText.bandTops(["a [0x01 resolution 18-20]", "b [0x02 resolution 22]"]))
    }

    private func line(_ text: String, file: String = "lines") throws -> DefaultRuleLine {
        try XCTUnwrap(DefaultRuleLine(file: file, text: text))
    }

    private func claim(_ type: Int, tags: [String: Int]) -> CodeClaim {
        (type, tags.values.reduce(0, +), [], tags, [:])
    }
}
