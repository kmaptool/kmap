import XCTest

@testable import kmap

final class AerialwayPassTests: RuleTestCase {
    /// A receiver does not route on 0x25 and 0x38.
    func testLiftsAreDrawnAndNeverRouted() {
        for words in [english, russian] {
            let rules = AerialwayPass(words: words).rules
            for tag in ["cable_car", "chair_lift", "t-bar", "goods"] {
                XCTAssertTrue(rules.contains("aerialway=" + tag))
            }
            XCTAssertFalse(rules.contains("road_class"))
            XCTAssertEqual(Set(rules.allMatches("\\[0x[0-9a-f]+")), ["[0x25", "[0x38"])
            XCTAssertTrue(rules.contains("name '\(words("aerialway.cable-car"))'"))
            XCTAssertEqual(hasCyrillic(rules), words.cyrillic)
        }
    }

    func testTheRulesGoAheadOfFinalize() throws {
        let rules = try run(AerialwayPass(words: english), on: "a=b [0x01]\n<finalize>\n", in: "lines")
        XCTAssertTrue(rules.hasPrefix("a=b [0x01]\n") && rules.hasSuffix("\n<finalize>\n"))
    }
}
