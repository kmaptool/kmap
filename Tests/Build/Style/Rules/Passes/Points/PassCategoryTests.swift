import XCTest

@testable import kmap

final class PassCategoryTests: RuleTestCase {
    private var a: String { russian("terrain.pass-a") }
    private var b: String { russian("terrain.pass-b") }
    private var none: String { russian("terrain.pass-none") }

    /// `~` of mkgmap takes the whole value.
    private func matches(_ value: String, _ pattern: String) -> Bool {
        value.range(of: "^(\(pattern))$", options: .regularExpression) != nil
    }

    private func label(_ value: String, _ words: StyleWords) -> String {
        PassCategory.label(words).dropFirst("${rtsa_scale|".count).dropLast().split(separator: "|")
            .reduce(value) { out, filter in
                let parts = filter.dropFirst("subst:".count).components(separatedBy: "~>")
                return out.replacingOccurrences(of: parts[0], with: parts[1], options: .regularExpression)
            }
    }

    /// As a North Caucasus extract has them.
    func testEveryCategoryIsReadInEitherAlphabet() {
        for value in [
            none, "1\(a)", "1\(b)*", "2\(a)", "2\(b)-3\(a)", "\(none)-1\(a)", "3\(b)*", "\(none)*",
            "1A", "1B", "2a", "n/c", "nc", "1A\u{2013}1B", "1A - 1B", "1A/1B"
        ] { XCTAssertTrue(matches(value, PassCategory.pattern), value) }
        for value in ["1\(b)?", "1\(a) winter", "4A", "1C", "yes", "2A-"] {
            XCTAssertFalse(matches(value, PassCategory.pattern), value)
        }
    }

    func testTheCategoryIsWrittenInTheAlphabetOfTheMap() {
        XCTAssertEqual(label("1B", russian), "1\(b)")
        XCTAssertEqual(label("2a*", russian), "2\(a)*")
        XCTAssertEqual(label("N/C", russian), none)
        XCTAssertEqual(label("nc", russian), none)
        XCTAssertEqual(label("1\(b)", english), "1B")
        XCTAssertEqual(label("\(none)-1\(a)", english), "n/c-1A")
        XCTAssertEqual(label("3\(b)*", english), "3B*")
        XCTAssertEqual(label("1a \u{2014} 1b", english), "1A-1B")
        XCTAssertEqual(label("1A / 1B*", english), "1A/1B*")
    }

    func testANameWithACategoryIsKnown() {
        XCTAssertTrue(matches("Sovy 2, 2863 (1\(a))", PassCategory.inName))
        XCTAssertTrue(matches("1\(b)?", PassCategory.inName))
        for name in ["Kara-Tyube", "Sovy 2, 2863", "Lincoln"] {
            XCTAssertFalse(matches(name, PassCategory.inName), name)
        }
    }

    func testTheCategoryNamesAPassAheadOfTheNameRulesAndDrawsNothing() throws {
        let stock = "natural=peak [0x6616 resolution 24]\ninclude 'inc/name';\n"
        let rules = try run(PassCategoryPass(words: english), on: stock, in: "points")
        let named = try XCTUnwrap(rules.range(of: "{ name '${ref} ${name} ("))
        let alone = try XCTUnwrap(rules.range(of: "{ name 'Pass ${ref} ${rtsa_scale|"))
        XCTAssertLessThan(named.lowerBound, alone.lowerBound)
        XCTAssertLessThan(alone.lowerBound, try XCTUnwrap(rules.range(of: "include 'inc/name'")).lowerBound)
        XCTAssertEqual(rules.components(separatedBy: "[0x").count, 2, "the peak alone")
        XCTAssertTrue(rules.contains(" & name=* & !(name ~ '\(PassCategory.inName)') { name '"), "said already")

        _ = try run(PassCategoryPass(words: english), on: "a=b", in: "points")
        XCTAssertEqual(warnings.count, 1, "no inc/name")
    }
}
