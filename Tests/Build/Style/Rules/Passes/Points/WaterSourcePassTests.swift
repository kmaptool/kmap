import XCTest

@testable import kmap

final class WaterSourcePassTests: RuleTestCase {
    private let stock = "amenity=drinking_water [0x5000 resolution 24]\n"

    func testTheRulesGoAheadOfTheStockOneWhichWouldAnswerFirst() throws {
        for words in [english, russian] {
            let rules = try run(WaterSourcePass(words: words), on: "a=b\n" + stock, in: "points")
            XCTAssertTrue(rules.hasPrefix("a=b\n") && rules.hasSuffix("\n" + stock), rules)
            for rule in [
                "amenity=drinking_water & natural=spring { delete amenity }",
                "man_made=water_well & name=* { name '${name} (", "natural=geyser & name!=* { name '"
            ] { XCTAssertTrue(rules.contains(rule), rule) }
            XCTAssertEqual(hasCyrillic(rules), words.cyrillic)
        }
    }

    func testAMissingStockRuleIsSaid() throws {
        XCTAssertEqual(try run(WaterSourcePass(words: english), on: "a=b", in: "points"), "a=b")
        XCTAssertEqual(warnings.count, 1)
    }
}
