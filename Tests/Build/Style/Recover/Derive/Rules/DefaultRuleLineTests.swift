import XCTest

@testable import kmap

final class DefaultRuleLineTests: XCTestCase {
    func testTheClassOfARoadIsRead() throws {
        for (rule, roadClass) in [
            (["highway=trunk [0x02 road_class=4 road_speed=5 resolution 15]"], 4),
            (["highway=path", "    [0x0e road_class=0 road_speed=0 resolution 22]"], 0),
            (["waterway=river [0x1f resolution 18]"], nil)
        ] as [([String], Int?)] {
            XCTAssertEqual(try XCTUnwrap(DefaultRuleLine(file: "lines", rule: rule)).roadClass, roadClass)
        }
    }

    func testALineRewritesKeepingItsWidth() throws {
        let line = try XCTUnwrap(
            DefaultRuleLine(
                file: "points",
                text: "place=hamlet & name=* [0x0b00 resolution 24]"
            )
        )
        XCTAssertTrue(line.emits(0x0b00))
        XCTAssertEqual(
            line.rewritten(to: 0x2a00),
            "place=hamlet & name=* [0x2a00 resolution 24]",
            "the token keeps its four digits"
        )
        XCTAssertEqual(
            line.rewritten(to: 0x900),
            "place=hamlet & name=* [0x0900 resolution 24]",
            "a shorter code is padded, not shrunk"
        )
    }

    func testARuleIsNarrowedToOpenGroundAsAWhole() throws {
        for (text, open) in [
            ("shop=* {add name='x'} [0x08 resolution 22]", "shop=* & building!=* {add name='x'} [0x08 resolution 22]"),
            ("amenity=cafe | amenity=bar [0x08]", "(amenity=cafe | amenity=bar) & building!=* [0x08]"),
            ("(a=b | c=d) & e=f [0x08]", "((a=b | c=d) & e=f) & building!=* [0x08]"),
            ("building=* | amenity=bar [0x08]", nil)
        ] as [(String, String?)] {
            let rule = try XCTUnwrap(DefaultRuleLine(file: "polygons", text: text))
            XCTAssertEqual(rule.narrowedToOpenGround(), open.map { [$0] })
        }
    }

    func testALineTellsWhetherTheReadingGoesOn() throws {
        let road = try XCTUnwrap(
            DefaultRuleLine(
                file: "lines",
                text:
                    "highway=path & a!=b {set c=d} [0x16 road_class=0 road_speed=0 resolution 22 continue with_actions]"
            )
        )
        XCTAssertEqual(road.number, 0x16)
        XCTAssertTrue(road.goesOn)
        XCTAssertTrue(road.isRoad)
        let split = try XCTUnwrap(
            DefaultRuleLine(file: "lines", text: "highway=path", continuation: "    [0x16 resolution 22] # continue")
        )
        XCTAssertFalse(split.goesOn)
        XCTAssertFalse(split.isRoad)
    }

    /// In the language of the map: `x=y` is `x=z` there.
    func testARuleIsNarrowedByAlternativesByAFamilyOrByMore() throws {
        for (rule, asked, here, narrowed) in [
            ("(a=b | a=c) & x=y", "(a=b) & x=y", "(a=b | a=c) & x=z", "(a=b) & x=z"),
            ("a=b | a=c | a=d", "(a=b | a=d)", "a=b | a=c | a=d", "(a=b | a=d)"),
            ("(a=b | a=c) & x=y", "(a=d) & x=y", "(a=b | a=c) & x=z", nil),
            ("(a=b | a=c) & x=y", "(a=b)", "(a=b | a=c) & x=z", nil),
            ("(a=b | a=c) & x=y", "(a=b) & x=yy", "(a=b | a=c) & x=z", nil),
            ("(a=b | a=c) & x=y", "(a=b) & x=y & e=f", "(a=b | a=c) & x=z", "(a=b) & x=z & e=f"),
            ("(a=b | a=c) & x=y", "((a=b | a=c) & x=y) & e=f", "(a=b | a=c) & x=z", "((a=b | a=c) & x=z) & e=f"),
            (
                "(a=b | a=c | a=d) & x=y", "((a=b | a=c) & x=y) & e=f", "(a=b | a=c | a=d) & x=z",
                "((a=b | a=c) & x=z) & e=f"
            ),
            ("a=b | a=c | a=d", "((a=b | a=c)) & e=f", "a=b | a=c | a=d", "((a=b | a=c)) & e=f"),
            ("a=* & x=y", "a=b & x=y", "a=* & x=z", "a=b & x=z"),
            ("a=* & x=y", "(a=b | a=\"c d\") & x=y", "a=* & x=z", "(a=b | a=\"c d\") & x=z"),
            ("a=* & x=y", "a=b & x=y & e=f", "a=* & x=z", "a=b & x=z & e=f"),
            ("a=* & x=y", "b=c & x=y", "a=* & x=z", nil), ("a=b", "a=b & c!=d", "a=b", "a=b & c!=d"),
            ("a=b & x=y", "a=b & x=y & e=f", "a=b & x=z", "a=b & x=z & e=f"),
            ("a=b | a=c", "(a=b | a=c) & c!=d", "a=b | a=c", "(a=b | a=c) & c!=d"),
            ("a=b", "a=bc & c!=d", "a=b", nil), ("a=b", "c=d", "a=b", nil)
        ] as [(String, String, String, String?)] {
            let line = try XCTUnwrap(DefaultRuleLine(file: "points", text: rule + " {name 'x'} [0x10 resolution 24]"))
            XCTAssertEqual(line.narrowed(as: asked, in: here), narrowed, "\(rule) to \(asked)")
        }
    }

    func testARuleIsWrittenWithoutSomeOfItsAlternatives() {
        for (rule, left) in [
            (["(a=b | a=c) & x=y [0x01]"], ["(a=c) & x=y [0x01]"]), (["a=c | a=d [0x01]"], ["a=c | a=d [0x01]"]),
            (["a=b | a=\"x y\" [0x01]"], nil), (["a=b | a=\"x z\" [0x01]"], ["(a=\"x z\") [0x01]"]),
            (["((a=b | a=c) & x=y) & e=f [0x01]"], ["((a=c) & x=y) & e=f [0x01]"]),
            (["((a=b) & x=y) & e=f [0x01]"], nil),
            (["(a=c | (a=d & x=y)) & e=f [0x01]"], ["(a=c | (a=d & x=y)) & e=f [0x01]"]),
            (["a=* & x=y", "[0x01]"], ["a=* & x=y & a!=b & a!=\"x y\"", "[0x01]"]), (["a=b & x=y [0x01]"], nil),
            (["(a=b) & x=y [0x01]"], nil), (["a=\"x y\" & x=y", "[0x01]"], nil),
            (["a=bc & x=y [0x01]"], ["a=bc & x=y [0x01]"])
        ] as [([String], [String]?)] {
            XCTAssertEqual(DefaultRuleLine.without(["a=b", "a=x y"], rule), left, rule[0])
        }
        XCTAssertNil(DefaultRuleLine.without(["a=b", "a=c"], ["a=b | a=c [0x01]"]))
    }

    func testAFamilyHasNoAlternatives() throws {
        for (rule, head) in [
            ("shop=* & name=*", "shop=*"), ("shop=*", "shop=*"), ("healthcare=* | amenity=dentist", nil), ("a=b", nil)
        ] {
            XCTAssertEqual(DefaultRuleLine(file: "points", text: rule + " [0x10 resolution 24]")?.wildcardHead(), head)
        }
    }

    func testARuleOverTwoLinesIsNarrowedInItsCondition() throws {
        let line = try XCTUnwrap(DefaultRuleLine(file: "points", text: "a=b", continuation: "    [0x10 resolution 24]"))
        XCTAssertEqual(line.narrowed(by: ["c!=d", "e!=f"]), ["a=b & c!=d & e!=f", "    [0x10 resolution 24]"])
        XCTAssertEqual(line.narrowed(by: []), ["a=b", "    [0x10 resolution 24]"])
    }
}
