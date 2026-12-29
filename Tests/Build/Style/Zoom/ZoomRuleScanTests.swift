import XCTest

@testable import kmap

final class ZoomRuleScanTests: XCTestCase {
    func testABracketInARegularExpressionIsNoType() throws {
        let line = "highway=via_ferrata & via_ferrata_scale ~ '2[+-]?' [0x2b resolution 20]"
        let rule = try XCTUnwrap(ZoomRuleScan.rules(in: ["a=b [0x01 resolution 24]", line]).last)
        XCTAssertEqual(rule.condition, "highway=via_ferrata & via_ferrata_scale ~ '2[+-]?'")
        XCTAssertEqual(rule.type, "[0x2b resolution 20]")
        XCTAssertEqual(String(line[rule.typeRange]), rule.type)
    }

    /// A type on its own line belongs to the condition above it.
    func testARuleSplitOverLinesKeepsItsCondition() {
        let rules = ZoomRuleScan.rules(in: [
            "# a comment",
            "(railway=rail | railway=tram | railway=subway) & !(tunnel=yes)",
            "\t[0x14 resolution 22]",
            "",
            "waterway=* & waterway!=no",
            "    {add name='${waterway}'} [0x26 resolution 24]",
            "highway=path [0x16 resolution 23]"
        ])
        XCTAssertEqual(rules.count, 3)
        XCTAssertTrue(rules[0].condition.contains("railway=rail"))
        // The action block is not part of the condition, or the rule would match any tag in `add
        // name=`.
        XCTAssertTrue(rules[1].condition.contains("waterway=*"))
        XCTAssertTrue(rules[2].condition.contains("highway=path"))
        XCTAssertEqual(ZoomRuleScan.resolution(in: rules[0].type)?.value, 22)
    }

    /// A condition without a type does not continue after a blank line or a comment: mkgmap allows
    /// neither inside a rule.
    func testAPendingConditionDoesNotOutliveTheRule() {
        let rules = ZoomRuleScan.rules(in: [
            "natural=wood",
            "",
            "[0x50 resolution 19]"
        ])
        XCTAssertTrue(rules.isEmpty)
    }
}
