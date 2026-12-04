import XCTest

@testable import kmap

final class RuleRetypingTests: XCTestCase {
    private func retyped(_ text: String, _ old: [String], _ new: [String]) -> String? {
        var text = text
        return RuleRetyping.apply(old: old, new: new, to: &text) ? text : nil
    }

    func testTheTypeIsThatOfTheRule() {
        let old = ["a=b [0x11 resolution 24]"], new = ["a=b [0x12 resolution 24]"]
        XCTAssertEqual(
            retyped("a=b {name 'x'}\n    [0x11 resolution 22]", old, new),
            "a=b {name 'x'}\n    [0x12 resolution 22]"
        )
        for other in [
            "a=b {name 'x'} [0x10 resolution 24]\nc=d [0x11 resolution 24]", "a=b [0x1101 resolution 24]", "a=b",
            "a=b & c=d [0x11 resolution 24]", "# a=b [0x11 resolution 24]"
        ] { XCTAssertNil(retyped(other, old, new), other) }
    }

    func testAnEntryWithoutAReplacementDeletesEveryLineOfTheRule() {
        XCTAssertEqual(
            retyped("x=y\na=b {name 'x'}\n    [0x11 resolution 22]\nc=d", ["a=b [0x11 resolution 24]"], []),
            "x=y\nc=d"
        )
    }

    func testStrokesGoAboveTheRuleAndItKeepsToItsBand() {
        XCTAssertEqual(
            retyped(
                "a=b {name 'x'} [0x11 resolution 20]",
                ["a=b {name 'y'} [0x11 resolution 22]"],
                ["a=b {name 'y'} [0x100 resolution 22 continue]", "a=b {name 'y'} [0x12 resolution 18-22]"]
            ),
            "a=b [0x100 resolution 20 continue]\na=b {name 'x'} [0x12 resolution 20-22]"
        )
    }

    func testAnEntryAboutAnotherRuleTooIsRefused() {
        let rule = "a=b [0x11 resolution 22]"
        XCTAssertNil(retyped(rule, ["a=b [0x11 resolution 24]"], ["c=d [0x10]", "a=b [0x12]"]))
        XCTAssertNil(retyped(rule, ["a=b [0x11 resolution 24]"], ["a=b {set c=d}"]), "no type")
    }

    func testAStrokeLosesItsNameAndKeepsItsOtherActions() {
        XCTAssertEqual(
            RuleRetyping.stroke("waterway=river {name '${name}'; set kmap:x=1} [0x26 resolution 22]", at: nil),
            "waterway=river {set kmap:x=1} [0x26 resolution 22]"
        )
        XCTAssertEqual(
            RuleRetyping.stroke("waterway=river {name '${name}'} [0x26 resolution 22]", at: "resolution 20"),
            "waterway=river [0x26 resolution 20]"
        )
        XCTAssertEqual(
            RuleRetyping.stroke("waterway=river [0x26 resolution 18-21]", at: "resolution 20"),
            "waterway=river [0x26 resolution 18-21]"
        )
    }

    func testABandIsNoCoarserThanTheRuleIsDrawnNow() {
        let band = ZoomBand(low: 18, high: 22)
        XCTAssertEqual(RuleRetyping.pinned("a=b [0x1f resolution 20]", to: band), "a=b [0x1f resolution 20-22]")
        for (line, band) in [
            ("a=b [0x1f resolution 23]", band), ("a=b [0x1f resolution 19-21]", band), ("a=b [0x1f resolution 20]", nil)
        ] { XCTAssertEqual(RuleRetyping.pinned(line, to: band), line) }
    }
}
