import XCTest

@testable import kmap

final class TrailWarningPassTests: RuleTestCase {
    private let stock = "highway=path [0x0e resolution 23]\n"

    /// mkgmap names by the first match.
    func testAGradeWithItsVisibilityComesBeforeEachAlone() throws {
        let rules = try run(TrailWarningPass(words: english), on: stock, in: "lines").components(separatedBy: "\n")
        func at(_ text: String) throws -> Int { try XCTUnwrap(rules.firstIndex { $0.contains(text) }, text) }
        let both = try at("sac_scale=demanding_alpine_hiking & (trail_visibility=no")
        XCTAssertTrue(rules[both].hasSuffix("{ name '${name} (demanding alpine terrain T5, path disappears)' }"))
        let grade = try at("sac_scale=demanding_alpine_hiking & name!=* { name 'demanding alpine terrain T5' }")
        let lost = try XCTUnwrap(rules.firstIndex { $0.hasPrefix("(trail_visibility=no") })
        XCTAssertLessThan(try at("via_ferrata_scale!=0 & name=*"), both, "a via ferrata says so first")
        XCTAssertLessThan(both, grade)
        XCTAssertLessThan(grade, lost)
    }

    func testAnEasyPathIsNotLabelled() throws {
        let rules = try run(TrailWarningPass(words: english), on: stock, in: "lines")
        XCTAssertFalse(rules.contains("sac_scale=hiking"))
        XCTAssertFalse(rules.contains("sac_scale=mountain_hiking"))
        XCTAssertTrue(
            rules.contains("sac_scale=difficult_alpine_hiking & name!=* { name 'difficult alpine terrain T6' }")
        )
    }

    func testTheLabelsDrawNothingAndComeFirst() throws {
        let rules = try run(TrailWarningPass(words: russian), on: stock, in: "lines")
        XCTAssertTrue(rules.hasSuffix(stock))
        XCTAssertFalse(rules.dropLast(stock.count).contains("[0x"))
        XCTAssertTrue(hasCyrillic(rules))
    }
}
