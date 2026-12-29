import XCTest

@testable import kmap

final class RuleNarrowingTests: XCTestCase {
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
            XCTAssertEqual(RuleNarrowing.narrowed(line.text, as: asked, in: here), narrowed, "\(rule) to \(asked)")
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
            XCTAssertEqual(RuleNarrowing.without(["a=b", "a=x y"], rule), left, rule[0])
        }
        XCTAssertNil(RuleNarrowing.without(["a=b", "a=c"], ["a=b | a=c [0x01]"]))
    }

    func testAFamilyHasNoAlternatives() {
        for (rule, head) in [
            ("shop=* & name=*", "shop=*"), ("shop=*", "shop=*"), ("healthcare=* | amenity=dentist", nil), ("a=b", nil)
        ] {
            XCTAssertEqual(RuleNarrowing.wildcardHead(of: rule + " [0x10 resolution 24]"), head)
        }
    }
}
