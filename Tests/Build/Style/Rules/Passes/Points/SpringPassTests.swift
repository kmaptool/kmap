import XCTest

@testable import kmap

final class SpringPassTests: RuleTestCase {
    private let stock = "natural=spring [0x6511 resolution 24]\n"

    func testTheRulesGoAheadOfTheStockOneWhichWouldAnswerFirst() throws {
        for words in [english, russian] {
            let rules = try run(SpringPass(words: words), on: "a=b\n" + stock, in: "points")
            XCTAssertTrue(rules.hasPrefix("a=b\n") && rules.hasSuffix("\n" + stock), rules)
            for rule in [
                "natural=spring & drinking_water=no { name '${name|def:", "natural=spring & drinking_water=boil { name",
                "natural=spring & intermittent=yes { name", "natural=spring & seasonal=yes { name"
            ] { XCTAssertTrue(rules.contains(rule), rule) }
            XCTAssertEqual(hasCyrillic(rules), words.cyrillic)
        }
    }

    /// A spring alone has no label, and the pass for taps deletes its `amenity`.
    func testADrinkingWaterTagIsSaidWhereNothingElseIs() throws {
        for words in [english, russian] {
            let rules = try run(SpringPass(words: words), on: stock, in: "points")
            let label = "natural=spring & kmap:drinking=yes & name!=* { name '\(words("spring.drinking"))' }"
            XCTAssertTrue(rules.hasSuffix("\(label)\n\n\(stock)"), rules)
        }
    }

    func testTheWorstNewsComesFirst() throws {
        let rules = try run(SpringPass(words: english), on: stock, in: "points")
        let at = try ["drinking_water=no", "drinking_water=boil", "intermittent=yes", "seasonal=yes"]
            .map { try XCTUnwrap(rules.range(of: $0), $0).lowerBound }
        XCTAssertEqual(at, at.sorted())
    }

    func testAMissingStockRuleIsSaid() throws {
        XCTAssertEqual(try run(SpringPass(words: english), on: "a=b", in: "points"), "a=b")
        XCTAssertEqual(warnings.count, 1)
    }
}
