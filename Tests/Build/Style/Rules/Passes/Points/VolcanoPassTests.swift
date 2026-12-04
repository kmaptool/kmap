import XCTest

@testable import kmap

final class VolcanoPassTests: RuleTestCase {
    private let stock = "natural=rock [0x6614 resolution 24]\nnatural=volcano [0x2c0c resolution 24]\n"

    func testOnlyAnActiveVolcanoKeepsTheIconAndOthersAreSummits() throws {
        XCTAssertEqual(
            try run(VolcanoPass(), on: stock, in: "points"),
            """
            natural=rock [0x6614 resolution 24]
            natural=volcano & volcano:status=active [0x2c0c resolution 24]
            natural=volcano & name=* & ele=* {name '${name} ${ele}'} [0x6616 resolution 24]
            natural=volcano & name=* {name '${name}'} [0x6616 resolution 24]
            natural=volcano & ele=* {name '${ele}'} [0x6616 resolution 24]
            natural=volcano [0x6616 resolution 24]

            """
        )
        let shifted = stock.replacingOccurrences(of: "24", with: "22")
        XCTAssertTrue(
            try run(VolcanoPass(), on: shifted, in: "points").contains("status=active [0x2c0c resolution 22]")
        )
    }

    func testAStyleWithoutTheRuleIsLeftAlone() throws {
        XCTAssertEqual(try run(VolcanoPass(), on: "natural=peak [0x6616]", in: "points"), "natural=peak [0x6616]")
    }

    func testTheHideCatalogueNamesARuleItWrites() throws {
        let rules = try run(VolcanoPass(), on: stock, in: "points")
        let feature = try XCTUnwrap(HideableFeatures.feature(id: "natural-volcano"))
        for rule in feature.substitutions { XCTAssertTrue(rules.contains(rule.old), rule.old) }
    }
}
