import XCTest

@testable import kmap

final class AdditionSheetTests: DeriveTestCase {
    func testAnAddedRuleRunsToTheFinestZoom() {
        var code = CodeEvidence(kind: .area, type: 0x25)
        for id in Int64(1)...Int64(6) {
            code.sources[id] = ["power": "plant"]
            code.sourceZoom[id] = 22
        }
        code.resolutions = [22: 6, 23: 6, 24: 6]
        code.elements = 6
        let report = derive(["A25": code])
        XCTAssertTrue(report.sheet.contains("power=plant [0x25 resolution 22-24]"), report.sheet)
    }

    func testAMeaningWithNoRuleAtAllGetsOneWritten() {
        var seed: Int64 = 0
        let report = derive([
            "L11518": forCode(
                .line,
                0x11518,
                seed: &seed,
                [(["natural": "ridge"], 277)]
            )
        ])
        XCTAssertEqual(report.outcomes["L11518"]?.status, .resolved)
        XCTAssertTrue(
            report.sheet.contains("+ natural=ridge [0x11518 resolution"),
            "the rule is written from the meaning the witnesses agree on"
        )
        let rows = report.sheet.split(separator: "\n").map(String.init)
        XCTAssertEqual(rows.first, "@@ lines")
        XCTAssertEqual(rows[1], "- highway=trunk [0x02 road_class=4 road_speed=5 resolution 15]")
        XCTAssertEqual(rows.last, "+ highway=trunk [0x02 road_class=4 road_speed=5 resolution 15]")
    }

    func testANewRuleIsNotAnchoredOnALineTheSheetRewrites() {
        var seed: Int64 = 0
        let report = derive([
            // This code takes the fixture's first rule, so the addition must anchor elsewhere.
            "L11517": forCode(.line, 0x11517, seed: &seed, [(["highway": "trunk"], 60)]),
            "L11518": forCode(.line, 0x11518, seed: &seed, [(["natural": "ridge"], 277)])
        ])
        XCTAssertTrue(report.sheet.contains("+ natural=ridge [0x11518 resolution"))
        let anchors = report.sheet.split(separator: "\n").filter { $0.hasPrefix("- ") }
        XCTAssertEqual(
            Set(anchors).count,
            anchors.count,
            "no line is named by two substitutions"
        )
    }

    func testAFamilyWeHaveNoRuleForGetsOneFamilyRule() {
        var seed: Int64 = 0
        let report = derive([
            "L12207": forCode(
                .line,
                0x12207,
                seed: &seed,
                [
                    (["building": "yes"], 763),
                    (["building": "house"], 110),
                    (["building": "residential"], 52)
                ]
            )
        ])
        XCTAssertEqual(report.outcomes["L12207"]?.status, .resolved)
        XCTAssertTrue(report.sheet.contains("+ building=* [0x12207"), report.sheet)
        XCTAssertFalse(report.sheet.contains("+ building=yes [0x12207"), report.sheet)
    }

    func testTwoCodesOverTheSameNewMeaningAreLayeredAdditions() {
        var seed: Int64 = 0
        let base = forCode(.line, 0x13, seed: &seed, [(["man_made": "pier"], 131)])
        seed = 0  // the same elements, seen under the other code
        let stroke = forCode(.line, 0x11f11, seed: &seed, [(["man_made": "pier"], 131)])
        let report = derive(["L13": base, "L11f11": stroke])
        let lines = report.sheet.components(separatedBy: "\n").filter { $0.hasPrefix("+ man_made=pier") }
        XCTAssertEqual(lines.count, 2, "sheet:\n\(report.sheet)")
        guard lines.count == 2 else { return }
        XCTAssertTrue(lines[0].hasSuffix("continue]"), "the first of two layers continues: \(lines)")
        XCTAssertFalse(lines[1].contains("continue"))
        XCTAssertTrue(lines[0].contains("[0x13 "), "ties broken by type, lowest first: \(lines)")
    }

    func testAFamilyRuleAnswersForTagsWithNoRuleOfTheirOwn() {
        // A foreign code drawing buildings re-aims the `building=*` family rule rather than adding
        // a duplicate.
        var seed: Int64 = 0
        let report = derive([
            "A99": forCode(
                .area,
                0x99,
                seed: &seed,
                [(["building": "yes"], 10)]
            )
        ])
        XCTAssertTrue(
            report.sheet.contains(
                "+ building=* & building!=no [0x99 resolution 24]"
            ),
            report.sheet
        )
        XCTAssertFalse(
            report.sheet.contains(
                "their style draws building=yes, ours had"
                    + " no rule"
            ),
            report.sheet
        )
    }

    func testALineAdditionOverAnAreaKeepsLooking() {
        var seed: Int64 = 0
        let report = derive([
            "L12207": forCode(
                .line,
                0x12207,
                seed: &seed,
                [
                    (["building": "yes"], 400),
                    (["building": "house"], 90),
                    (["building": "shed"], 40)
                ]
            )
        ])
        // Banded where the evidence knows the zooms, `continue` either way; hand-built evidence
        // records none, so the typical zoom stays.
        XCTAssertTrue(
            report.sheet.contains("+ building=* [0x12207 resolution 22 continue]"),
            report.sheet
        )
    }

    func testMembersOfAKeyWithoutRulesBecomeOneFamily() throws {
        let rules = try MiniRuleBook.load()
        let families = AdditionSheet.families(
            of: [
                addition("shop=bakery", 0x2e01, 9), addition("shop=books", 0x2e01, 8), addition("shop=toys", 0x2e01, 7)
            ],
            kind: .point,
            rules: rules
        )
        XCTAssertEqual(families.map(\.tag), ["shop=*"])
        XCTAssertEqual(families.first?.witnesses, 24)
    }

    func testAKeyOurRulesNameStaysMemberByMember() throws {
        let rules = try MiniRuleBook.load()
        let kept = AdditionSheet.families(
            of: [
                addition("amenity=bank", 0x2f06, 9), addition("amenity=atm", 0x2f06, 8),
                addition("amenity=cafe", 0x2f06, 7)
            ],
            kind: .point,
            rules: rules
        )
        XCTAssertEqual(kept.map(\.tag), ["amenity=bank", "amenity=atm", "amenity=cafe"])
    }

    func testAnAdditionIsWrittenAboveTheFirstRule() throws {
        let rules = try MiniRuleBook.load()
        var claims = RuleClaims(defaultsOf: [])
        claims.add(addition("leisure=park", 0x20, 6), kind: .area)
        var writer = SheetWriter(claims: claims, witnessedSlots: [], typDefined: [:], rules: rules)
        let sheet = writer.write()
        XCTAssertEqual(sheet.first, "@@ polygons")
        XCTAssertTrue(sheet.contains { $0.hasPrefix("+ leisure=park [0x20 resolution ") }, "\(sheet)")
        XCTAssertEqual(sheet.last, "+ highway=footway [0x16 resolution 23]")
    }

    private func addition(_ tag: String, _ type: Int, _ witnesses: Int) -> RuleAddition {
        RuleAddition(
            tag: tag,
            key: String(tag.split(separator: "=")[0]),
            type: type,
            witnesses: witnesses,
            ids: [Int64(witnesses)]
        )
    }
}
