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

    /// Made while grass shared the number of the grassland.
    func testARuleIsFoundByTheNumberThatItHadBefore() {
        for number in WidenedNumber.all {
            guard let was = number.was.map(TypeMeaning.hex) else { continue }
            let now = TypeMeaning.hex(number.now), old = ["a=b [\(was) resolution 24]"],
                new = ["a=b [0x01 resolution 24]"]
            XCTAssertEqual(retyped("a=b [\(now) resolution 22]", old, new), "a=b [0x01 resolution 22]", now)
            XCTAssertEqual(
                retyped("a=b [\(now) resolution 22]\na=b [\(was) resolution 21]", old, new),
                "a=b [\(now) resolution 22]\na=b [0x01 resolution 21]",
                "the number itself goes before"
            )
            XCTAssertNil(retyped("a=b [\(was) resolution 22]", ["a=b [\(now) resolution 24]"], new), was)
        }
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

    func testTheWordsOfANoteMayBeInAnotherLanguage() {
        func rule(_ stem: String, _ rest: String) -> String { "a=b & \(JavaPattern.nameSaying(stem)) \(rest)" }
        XCTAssertEqual(
            retyped(
                rule("кипят", "{ name 'x' } [0x11 resolution 24]"),
                [rule("boil", "[0x11 resolution 24]")],
                [rule("boil", "[0x100 resolution 24 continue]"), rule("boil", "[0x12 resolution 24]")]
            ),
            rule("кипят", "[0x100 resolution 24 continue]") + "\n" + rule("кипят", "{ name 'x' } [0x12 resolution 24]")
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
        for (line, band, pinned) in [
            ("a=b [0x1f resolution 20]", band, "a=b [0x1f resolution 20-22]"),
            ("a=b [0x1f resolution 23]", band, nil),
            ("a=b [0x1f resolution 19-21]", band, "a=b [0x1f resolution 19-21]"),
            ("a=b [0x1f resolution 20]", nil, "a=b [0x1f resolution 20]")
        ] as [(String, ZoomBand?, String?)] {
            XCTAssertEqual(RuleRetyping.pinned(line, to: band, from: "a=b [0x11 resolution 20]"), pinned)
        }
    }

    func testAnEndThatTheEntryLeavesAloneStays() {
        for (old, entry, here, pinned) in [
            ("20-23", "20-24", "20-23", "20-24"), ("20-23", "20-24", "18-21", "18-24"),
            ("20-23", "21-23", "20-22", "21-22"),
            ("20-23", "20-22", "18-23", "18-22"), ("20-23", "20-23", "24", "24"), ("20-23", "20-21", "20-22", "20-21")
        ] {
            XCTAssertEqual(
                RuleRetyping.pinned(
                    "a=b [0x1f resolution \(here)]",
                    to: ZoomBand(of: "resolution \(entry)"),
                    from: "a=b [0x11 resolution \(old)]"
                ),
                "a=b [0x1f resolution \(pinned)]",
                "\(old) to \(entry), here \(here)"
            )
        }
    }

    func testAStrokeWithoutAZoomHereIsLeftOutAndTheRuleDrawsNothing() {
        let old = ["a=b [0x11 resolution 20]"]
        XCTAssertEqual(
            retyped(
                "a=b [0x11 resolution 23]",
                old,
                ["a=b [0x12 resolution 20-22 continue]", "a=b [0x13 resolution 23]"]
            ),
            "a=b [0x12 resolution 20-22 continue]\na=b [0x13 resolution 23]"
        )
        XCTAssertEqual(
            retyped("a=b [0x11 resolution 23]", old, ["a=b [0x12 resolution 20-22]"]),
            "a=b [0x12 resolution 25]"
        )
    }

    func testARuleGoesOnWhereTheEntryDoes() {
        XCTAssertEqual(
            retyped(
                "a=b {name 'x'} [0x11 resolution 22]",
                ["a=b [0x11 resolution 22]"],
                ["a=b [0x12 resolution 22 continue]"]
            ),
            "a=b {name 'x'} [0x12 resolution 22 continue]"
        )
    }

    /// Their map draws it only further out than the rule does.
    func testABandBeforeTheRuleStartsMovesIt() {
        XCTAssertEqual(
            retyped(
                "a=b {name 'x'} [0x11 resolution 22]",
                ["a=b {name 'y'} [0x11 resolution 22]"],
                ["a=b {name 'y'} [0x12 resolution 21-21]"]
            ),
            "a=b {name 'x'} [0x12 resolution 21-21]"
        )
    }

    func testAnEntryThatMovesARuleCloserMovesItHereToo() {
        let old = ["a=b {name 'y'} [0x11 resolution 22]"]
        for (zoom, here, there) in [
            ("25", "20", "25"), ("25", "24", "25"), ("25", "18-21", "25"), ("23", "20", "23"), ("23", "18-24", "23-24"),
            ("23", "24", "24"), ("22", "20", "20"), ("20", "18", "18"), ("20", "24", "24")
        ] {
            XCTAssertEqual(
                retyped("a=b {name 'x'} [0x11 resolution \(here)]", old, ["a=b {name 'y'} [0x11 resolution \(zoom)]"]),
                "a=b {name 'x'} [0x11 resolution \(there)]",
                "to \(zoom), here \(here)"
            )
        }
    }

    func testTheNoteOfAPersonGoesWithTheNumber() {
        XCTAssertEqual(
            retyped(
                "a=b {name 'x'} [0x11 resolution 22]  # kmap: other",
                ["a=b [0x11 resolution 24]"],
                ["a=b [0x12 resolution 24]  # kmap: other  # kmap: was 0x11"]
            ),
            "a=b {name 'x'} [0x12 resolution 22]  # kmap: other  # kmap: was 0x11"
        )
    }

    func testARuleSplitByItsAlternativesKeepsTheLabelOfTheMap() {
        let old = "(a=b | a=c) & d=e {name 'x'} [0x11 resolution 22]"
        XCTAssertEqual(
            retyped(
                "(a=b | a=c) & d=e {name 'y'} [0x11 resolution 21]",
                [old],
                ["(a=b) & d=e {name 'x'} [0x11 resolution 25]", "(a=c) & d=e {name 'x'} [0x12 resolution 22]"]
            ),
            "(a=b) & d=e {name 'y'} [0x11 resolution 25]\n(a=c) & d=e {name 'y'} [0x12 resolution 21]"
        )
        XCTAssertEqual(
            retyped(
                "(a=b | a=c) & d=e [0x11 resolution 23]",
                ["(a=b | a=c) & d=e [0x11 resolution 20]"],
                ["(a=b) & d=e [0x12 resolution 20-22]", "(a=c) & d=e [0x11 resolution 20]"]
            ),
            "(a=b) & d=e [0x12 resolution 25]\n(a=c) & d=e [0x11 resolution 23]",
            "no rule below draws one that has no zoom here"
        )
        XCTAssertEqual(
            retyped(
                "a=b\n  {name 'y'} [0x11 resolution 21]",
                ["a=b", "  {name 'x'} [0x11 resolution 22]"],
                ["a=b & c!=d", "  {name 'x'} [0x11 resolution 25]"]
            ),
            "a=b & c!=d\n  {name 'y'} [0x11 resolution 25]"
        )
    }

    /// The words of the map take part in the condition, and the sheet has them in English.
    func testANarrowedRuleKeepsTheWordsOfTheMap() {
        let english = "a=b & name ~ '(?iuU).*\\bwell.*'", here = "a=b & name ~ '(?iuU).*\\bcolodez.*'"
        let stems = JavaPattern.withoutStems(english) == JavaPattern.withoutStems(here)
        XCTAssertTrue(stems)
        XCTAssertEqual(
            retyped(
                here + " {name 'y'} [0x11 resolution 24]",
                [english + " {name 'x'} [0x11 resolution 24]"],
                [english + " & c!=d {name 'x'} [0x11 resolution 25]"]
            ),
            here + " & c!=d {name 'y'} [0x11 resolution 25]"
        )
    }
}
