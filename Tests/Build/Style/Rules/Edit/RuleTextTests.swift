import XCTest

@testable import kmap

final class RuleTextTests: XCTestCase {
    func testABlockStandsApartHoweverItAndTheTextEnd() {
        for block in ["x=y [0x02]", "\n\nx=y [0x02]\n\n\n"] {
            for (above, apart) in [("", ""), ("a=b [0x01]", "\n\n"), ("a=b [0x01]\n", "\n"), ("a=b [0x01]\n\n", "")] {
                var text = above
                RuleText.insert(block, at: text.endIndex, in: &text)
                XCTAssertEqual(text, above + apart + "x=y [0x02]\n")
                text = above + "\n<finalize>\n"
                RuleText.insertBeforeFinalize(block, into: &text)
                XCTAssertTrue(text.hasSuffix("\nx=y [0x02]\n\n<finalize>\n"), text)
                XCTAssertFalse(text.contains("]x"), text)
            }
        }
    }

    func testTheRuleForEveryValueIsOneThatDrawsAndIsNarrowedByNothingElse() {
        let mopUp = """
            waterway=stream [0x18 resolution 22]

            # mop up any remaining water lines
            waterway=* & waterway!=no & (area=no | (is_closed()=false & mkgmap:mp_created!=true))
                {add name='${waterway|subst:"_=> "}'} [0x26 resolution 24]
            """
        let found = RuleText.catchAll(for: "waterway", in: mopUp)
        XCTAssertEqual(found.map { String(mopUp[$0...].prefix(9)) }, "# mop up ")
        for (key, rule) in [
            ("highway", "highway=* & motorroad=yes [0x02 resolution 18]"),
            ("highway", "highway=* [0x11f06 resolution 22 continue]"),
            ("highway", "highway=* & name=* {set mkgmap:street='${name}'}"),
            ("amenity", "tourism=* & area!=no [0x21 resolution 24]"),
            ("place", "place=* & population>1000 [0x0800 resolution 20]"),
            ("name", "name=* & name~'.*x.*' [0x2c resolution 20]"),
            ("highway", "highway=* & !(tunnel=yes) [0x06 resolution 22]")
        ] { XCTAssertNil(RuleText.catchAll(for: key, in: rule), rule) }
        let widened =
            "healthcare=* | amenity=dentist {add name='${healthcare}'; set kmap:x=yes} [0x0b resolution 22]  # may continue"
        XCTAssertEqual(RuleText.catchAll(for: "healthcare", in: widened), widened.startIndex)
    }

    func testARuleIsReplacedOnlyWhereItIsTheWholeRule() {
        let old = "shop=car [0x2f07 resolution 24]", new = "shop=car [0x2f08 resolution 24]"
        func replaced(_ text: String) -> String? {
            var text = text
            return RuleText.replaceRule(old, with: new, in: &text) ? text : nil
        }
        XCTAssertEqual(replaced("a=b\n\(old)\nc=d"), "a=b\n\(new)\nc=d")
        XCTAssertEqual(replaced("\(old)  # a note\n\(old)"), "\(new)  # a note\n\(new)")
        for other in ["name=* & \(old)", "# \(old)", "\(old) {name 'x'}", "", "  \(old)"] {
            XCTAssertNil(replaced(other), other)
        }
        XCTAssertEqual(replaced("a=b\r\n\(old)\r\nc=d"), "a=b\r\n\(new)\r\nc=d", "Windows line ends")
        XCTAssertEqual(RuleText.condition(of: "a=b\r\n[0x01]"), "a=b")
        var text = "a=b"
        XCTAssertFalse(RuleText.replaceRule("", with: "x", in: &text))
        XCTAssertEqual(text, "a=b")
    }

    func testTheNumberIsReadOutsideComments() {
        XCTAssertEqual(RuleText.code(of: "  a=b [0x2f06 resolution 24]"), 0x2f06)
        XCTAssertNil(RuleText.code(of: "# a=b [0x2f06 resolution 24]"))
        XCTAssertNil(RuleText.code(of: "a=b {set c=d}"))
        XCTAssertEqual(RuleText.code(of: "a=b [0x2f]", kind: .point), 0x2f00)
        XCTAssertEqual(RuleText.code(of: "a=b [0x2f]", kind: .line), 0x2f)
    }

    func testTheTypeTokenIsTheNumberWithoutTheRest() {
        XCTAssertEqual(RuleText.typeToken(of: "highway=path [0x16 road_class=0 resolution 23]"), "[0x16")
        XCTAssertEqual(RuleText.typeToken(of: "natural=wood [0x50]"), "[0x50")
        XCTAssertNil(RuleText.typeToken(of: "highway=path {set highway=footway}"))
    }

    func testTheConditionStopsAtTheActionsOrTheType() {
        XCTAssertEqual(RuleText.condition(of: "highway=steps {add bicycle=no} [0x0f]"), "highway=steps")
        XCTAssertEqual(RuleText.condition(of: "  waterway=canal [0x1f resolution 21]"), "waterway=canal")
        XCTAssertEqual(RuleText.condition(of: "a=b & c=d\n[0x01 resolution 24]"), "a=b & c=d")
        XCTAssertNil(RuleText.condition(of: "[0x01 resolution 24]"))
    }

    func testOnlyAnOccurrenceAtTheStartOfALineCounts() {
        let rule = "shop=car [0x2f07 resolution 24]"
        for (text, count) in [("", 0), (rule, 1), ("a=b\n\(rule)\n\(rule)", 2), ("# \(rule)\nname=* & \(rule)", 0)] {
            XCTAssertEqual(RuleText.occurrences(of: rule, in: text), count, text)
        }
        XCTAssertEqual(RuleText.occurrences(of: "", in: rule), 0)
    }

    func testOnlyALineOfItsOwnIsFinalize() {
        var text = "# ahead of <finalize>\na=b [0x01]\n<finalize>\nname=* {}\n"
        RuleText.insertBeforeFinalize("x=y [0x02]", into: &text)
        XCTAssertEqual(text, "# ahead of <finalize>\na=b [0x01]\n\nx=y [0x02]\n\n<finalize>\nname=* {}\n")
    }

    func testABlockGoesAheadOfFinalizeOrAfterIt() {
        for (rules, all) in [
            ("a=b [0x01]\n<finalize>\nc=d {}\n", "a=b [0x01]\n<finalize>\n\nx\n\nc=d {}\n\ny\n"),
            ("a=b [0x01]", "a=b [0x01]\n<finalize>\n\nx\n\ny\n"), ("a=b\n<finalize>", "a=b\n<finalize>\n\nx\n\ny\n")
        ] {
            var text = rules
            RuleText.prependToFinalize("x", in: &text)
            RuleText.appendToFinalize("y", in: &text)
            XCTAssertEqual(text, all)
        }
    }

    func testAHashInQuotesIsNoComment() {
        for (line, text) in [
            ("a=b [0x01]  # a note", "a=b [0x01]  "), ("a='#1' {name \"#2\"}", "a='#1' {name \"#2\"}"), ("# a=b", ""),
            ("", "")
        ] { XCTAssertEqual(String(RuleText.withoutComment(line)), text) }
    }
}
