import XCTest

@testable import kmap

final class RussianLabelPassTests: RuleTestCase {
    private func rules(in file: String) throws -> [String] {
        let text = try run(RussianLabelPass(), on: "stock=yes [0x01 resolution 24]\n", in: file)
        XCTAssertTrue(text.hasSuffix("stock=yes [0x01 resolution 24]\n"), "the labels come first")
        let rules = text.components(separatedBy: "\n").filter { $0.contains("{ name ") }
        XCTAssertGreaterThan(rules.count, 10)
        XCTAssertTrue(rules.allSatisfy { !$0.contains("[0x") && $0.contains(" & name!=*") }, "they draw nothing")
        // mkgmap reads `!` and `~` and refuses the style.
        XCTAssertFalse(text.contains("!~"))
        return rules
    }

    func testAPointTakesTheWordOnlyWithNothingElseToSay() throws {
        for rule in try rules(in: "points") {
            XCTAssertTrue(
                rule.contains("& name!=* & brand!=* & operator!=* { name '${ref}' | '")
                    || (rule.contains("& name!=* & brand!=* & operator!=* & ref=* & !(ref ~ '(?iuU)")
                        && rule.hasSuffix(" ${ref}' }")),
                rule
            )
            XCTAssertEqual(rule.hasPrefix("barrier="), rule.contains("mkgmap:area2poi!=true"), rule)
        }
    }

    func testABarrierNamesNoArea() throws {
        XCTAssertFalse(try rules(in: "polygons").contains { $0.hasPrefix("barrier=") })
    }

    /// An area reaches the line rules first, where the word waits for a brand.
    func testAnOpenLineAndABarrierTakeTheWordWhateverTheirOperator() throws {
        let lines = try rules(in: "lines")
        for rule in lines {
            XCTAssertTrue(
                rule.contains("brand!=* & operator!=*") || rule.contains("is_closed()=false")
                    || rule.hasPrefix("barrier="),
                rule
            )
        }
        let pier = try XCTUnwrap(WordList.rows(of: StyleAssets.russianLabels).first { $0.key == "man_made=pier" }).value
        XCTAssertTrue(
            lines.contains(
                "man_made=pier & name!=* & is_closed()=false & ref=* & !(ref ~ '(?iuU)\(pier)\\b.*') { name '\(pier) ${ref}' }"
            )
        )
    }

    /// It would end the statement.
    func testAValueWithASemicolonIsQuoted() throws {
        let conditions = try rules(in: "points").map { $0.components(separatedBy: " & ")[0] }.filter {
            $0.contains(";")
        }
        XCTAssertFalse(conditions.isEmpty)
        XCTAssertTrue(conditions.allSatisfy { $0.contains("='") && $0.hasSuffix("'") }, "\(conditions)")
    }
}
