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

    /// Of `healthcare=*` the kinds tell that are no alternatives, and it is read after `amenity=doctors`.
    func testAFamilyAmongTheAlternativesIsReadLast() throws {
        let text = "healthcare=* | amenity=dentist | amenity=doctors | healthcare=clinic [0x3002 resolution 24]"
        let rule = try line(text, file: "points")
        for (clinics, family) in [(2, 0x4b00), (3, 0x3002)] {
            let out = SheetRuleText.splitRule(
                rule,
                ranked: [
                    claim(0x4b00, tags: ["amenity=dentist": 9, "amenity=doctors": 9, "healthcare=clinic": 9]),
                    claim(0x3002, tags: ["healthcare=yes": clinics, "healthcare=clinic": 3])
                ]
            )
            let split = [
                "@@ points", "- " + text,
                "+ (amenity=dentist | amenity=doctors | healthcare=clinic) [0x4b00 resolution 24]",
                "+ (healthcare=*) [0x3002 resolution 24]"
            ]
            XCTAssertEqual(out, family == 0x3002 ? split : nil)
        }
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

    /// Else a school has the picture of a school and that of a church over it.
    func testAFamilyRuleThatGoesOnLeavesOutTheTagsWithARuleOfTheirOwn() throws {
        let rule = try line("building=* & amenity=* [0x13 resolution 24 continue]", file: "polygons")
        let out = SheetRuleText.splitRule(
            rule,
            ranked: [
                claim(0x1a, tags: ["building=church": 40]),
                claim(0x14, tags: ["building=school": DeriveThresholds.fewestOutright])
            ]
        )
        XCTAssertEqual(
            out,
            [
                "@@ polygons", "- building=* & amenity=* [0x13 resolution 24 continue]",
                "+ building=school & amenity=* [0x14 resolution 24 continue]",
                "+ building=* & amenity=* & building!=school [0x1a resolution 24 continue]"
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
            SheetRuleText.keeping(rule, under: [["highway=track [0x10e0b resolution 18-20 continue]"]]),
            ["+ highway=track [0x10e0b resolution 18-20 continue]", "+ highway=track [0x0a resolution 22]"]
        )
    }

    func testTheClosingRuleIsPinnedToTheZoomsItsCodeOwns() throws {
        let rule = try line("highway=track [0x0a resolution 20]")
        let lines = [rule.text]
        // Every stroke stops by the rule's finest zoom: the band runs to the finest.
        XCTAssertEqual(
            SheetRuleText.closing(lines, of: rule, owning: [21: 5, 22: 5], under: [["x [0x10e0b resolution 18-20]"]]),
            ["highway=track [0x0a resolution 21-\(finest)]"]
        )
        // A stroke reaching past it keeps the band to where the rule drew.
        XCTAssertEqual(
            SheetRuleText.closing(lines, of: rule, owning: [21: 5, 22: 5], under: [["x [0x10e0b resolution 18-23]"]]),
            ["highway=track [0x0a resolution 21-22]"]
        )
    }

    func testTheClosingRuleIsLeftAloneWithoutStrokesOnARoadOrPastItsZooms() throws {
        let rule = try line("highway=track [0x0a resolution 23]")
        XCTAssertEqual(SheetRuleText.closing([rule.text], of: rule, owning: [21: 5], under: []), [rule.text])
        XCTAssertEqual(
            SheetRuleText.closing(
                [rule.text],
                of: rule,
                owning: [21: 5, 22: 5],
                under: [["x [0x01 resolution 23-24]"]]
            ),
            [rule.text]
        )
        let road = try line("highway=track & road_class=1 [0x0a resolution 20]")
        XCTAssertEqual(
            SheetRuleText.closing([road.text], of: road, owning: [21: 5], under: [["x [0x01 resolution 18-20]"]]),
            [road.text]
        )
    }

    /// Peaks with 1 icon close up and another far out.
    func testNoZoomIsLeftEmptyBelowAStroke() throws {
        let rule = try line("natural=peak [0x01 resolution 24]")
        for (stroke, closed) in [("18-21", "22-24"), ("24-24", "24-24")] {
            XCTAssertEqual(
                SheetRuleText.closing(
                    [rule.text],
                    of: rule,
                    owning: [22: 5, 23: 5, 24: 5],
                    under: [["natural=peak [0x02 resolution \(stroke) continue]"]]
                ),
                ["natural=peak [0x01 resolution \(closed)]"]
            )
        }
    }

    func testAStrokeIsPinnedToTheBandItsCodeWasSeenAt() throws {
        let rule = try line("highway=track [0x0a resolution 22]")
        let layered = rule.layered(to: 0x10e0b)
        XCTAssertEqual(SheetRuleText.banded(rule, to: 0x10e0b, resolutions: [:]), layered)
        XCTAssertEqual(
            SheetRuleText.banded(rule, to: 0x10e0b, resolutions: [18: 3, 20: 4]),
            ["highway=track [0x10e0b resolution 18-20 continue]"]
        )
        XCTAssertEqual(
            SheetRuleText.banded(rule, to: 0x10e0b, resolutions: [18: 3, 20: 4], toFinest: true),
            ["highway=track [0x10e0b resolution 18-\(finest) continue]"]
        )
        let rail = try XCTUnwrap(DefaultRuleLine(file: "lines", rule: ["railway=rail", "[0x14 resolution 22]"]))
        XCTAssertEqual(
            SheetRuleText.banded(rail, to: 0x10e0b, resolutions: [20: 3]),
            ["railway=rail", "[0x10e0b resolution 20-20 continue]"]
        )
    }

    func testABareResolutionHasNoBandTop() {
        XCTAssertEqual(
            SheetRuleText.bandTops([["a", "[0x01 resolution 18-20]"], ["b [0x02 resolution 19-21]"]]),
            [20, 21]
        )
        XCTAssertNil(SheetRuleText.bandTops([["a [0x01 resolution 18-20]"], ["b [0x02 resolution 22]"]]))
    }

    private func line(_ text: String, file: String = "lines") throws -> DefaultRuleLine {
        try XCTUnwrap(DefaultRuleLine(file: file, text: text))
    }

    private func claim(_ type: Int, tags: [String: Int]) -> CodeClaim {
        (type, tags.values.reduce(0, +), [], tags, [:])
    }

    func testTheBandOfARule() {
        XCTAssertEqual(SheetRuleText.band(of: ["a=b", "[0x01 resolution 18-20]"]), ZoomBand(low: 18, high: 20))
        XCTAssertEqual(SheetRuleText.band(of: ["a=b [0x01 resolution 21]"]), ZoomBand(low: 21, high: finest))
        XCTAssertNil(SheetRuleText.band(of: ["a=b {name 'x'}"]))
        XCTAssertNil(SheetRuleText.band(of: []))
    }

    func testARuleIsPinnedToABand() {
        let rule = ["a=b", "[0x01 resolution 18 continue]"]
        XCTAssertEqual(
            SheetRuleText.pinned(rule, to: ZoomBand(low: 19, high: 21)),
            ["a=b", "[0x01 resolution 19-21 continue]"]
        )
        XCTAssertEqual(
            SheetRuleText.pinned(rule, to: ZoomBand(low: 20, high: finest)),
            ["a=b", "[0x01 resolution 20 continue]"]
        )
    }

    func testAnEntryStartsWhereItsNumberIsSeenCloser() {
        let entry = [
            "@@ points", "- a=b [0x01 resolution 20-22]", "+ a=b [0x02 resolution 20-22 continue]",
            "+ a=b [0x03 resolution 20-22]", "+ a=b [0x04 resolution 20]"
        ]
        let claims =
            [
                0x01: (0x01, 9, [], [:], [24: 9]), 0x02: (0x02, 9, [], [:], [21: 9, 23: 9]),
                0x03: (0x03, 9, [], [:], [21: 9]), 0x04: (0x04, 9, [], [:], [24: 9])
            ] as [Int: CodeClaim]
        XCTAssertEqual(
            SheetRuleText.starting(entry, by: claims),
            [entry[0], entry[1], "+ a=b [0x02 resolution 20-23 continue]", entry[3], entry[4]]
        )
    }

    func testAnEntryEndsAtAZoom() {
        XCTAssertEqual(
            SheetRuleText.ending(
                [
                    "- a=b [0x1 resolution 18]", "+ a=b [0x2 resolution 18-19 continue]",
                    "+ a=b [0x2 resolution 18-24]",
                    "+ a=b [0x1 resolution 18]", "+ a=b [0x1 resolution 23]"
                ],
                at: 21
            ),
            [
                "- a=b [0x1 resolution 18]", "+ a=b [0x2 resolution 18-19 continue]", "+ a=b [0x2 resolution 18-21]",
                "+ a=b [0x1 resolution 18-21]", "+ a=b [0x1 resolution 21-21]"
            ]
        )
    }
}
