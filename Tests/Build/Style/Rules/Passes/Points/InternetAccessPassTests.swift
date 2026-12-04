import XCTest

@testable import kmap

final class InternetAccessPassTests: RuleTestCase {
    private let stock = """
        internet_access=yes {name 'Internet ${name}' | 'Internet'} [0x2f12 resolution 24 continue]
        internet_access=* & internet_access!=no & internet_access!=yes
            {name 'Internet(${internet_access}) ${name}'} [0x2f12 resolution 24 continue]
        """

    func testWirelessIsARuleOfItsOwnAndNotOfTheRest() throws {
        let rules = try run(InternetAccessPass(), on: stock, in: "points").components(separatedBy: "\n")
        XCTAssertEqual(
            Array(rules[0...1]),
            ["wlan", "wifi"].map {
                "internet_access=\($0) {name 'Wi-Fi ${name}' | 'Wi-Fi'} [0x2f12 resolution 24 continue]"
            }
        )
        XCTAssertEqual(
            rules[3],
            "internet_access=* & internet_access!=no & internet_access!=yes & internet_access!=wlan"
                + " & internet_access!=wifi"
        )
        for rule in rules[0...2] { XCTAssertNotNil(HideableGenerator.rule(from: rule), rule) }
    }

    func testHalfOfTheStockRulesIsLeftAlone() throws {
        let half = String(stock.prefix { $0 != "\n" })
        XCTAssertEqual(try run(InternetAccessPass(), on: half, in: "points"), half)
    }
}
