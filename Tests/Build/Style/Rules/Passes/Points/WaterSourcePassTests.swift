import XCTest

@testable import kmap

final class WaterSourcePassTests: RuleTestCase {
    private let stock = "amenity=drinking_water [0x5000 resolution 24]\n"

    func testTheRulesGoAheadOfTheStockOneWhichWouldAnswerFirst() throws {
        for words in [english, russian] {
            let rules = try run(WaterSourcePass(words: words), on: "a=b\n" + stock, in: "points")
            XCTAssertTrue(rules.hasPrefix("a=b\n") && rules.hasSuffix("\n" + stock), rules)
            for rule in [
                "amenity=drinking_water & natural=spring { set kmap:drinking=yes; delete amenity }",
                "man_made=water_well & name=* { name '${name} (",
                "man_made=water_well & drinking_water=no & name=* { name '${name} (",
                "amenity=drinking_water & source_ref='http://rodnik.crimea.ua/' { set natural='spring'; set kmap:drinking=yes; delete amenity }",
                "natural=geyser & name!=* { name '"
            ] { XCTAssertTrue(rules.contains(rule), rule) }
            XCTAssertEqual(hasCyrillic(rules), words.cyrillic)
            // The first to match names the well.
            XCTAssertLessThan(
                try XCTUnwrap(rules.range(of: "drinking_water=boil & name!=*")).lowerBound,
                try XCTUnwrap(rules.range(of: "man_made=water_well & name")).lowerBound
            )
        }
    }

    func testAMissingStockRuleIsSaid() throws {
        XCTAssertEqual(try run(WaterSourcePass(words: english), on: "a=b", in: "points"), "a=b")
        XCTAssertEqual(warnings.count, 1)
    }
}
