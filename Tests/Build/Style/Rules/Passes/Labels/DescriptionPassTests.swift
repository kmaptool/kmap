import XCTest

@testable import kmap

final class DescriptionPassTests: RuleTestCase {
    private let stock = "a=b [0x01]\n<finalize>\nname=* { name '${name}' }\n"

    private func rules(
        _ carrier: BuildRecipe.DescriptionCarrier,
        cyrillic: Bool,
        in file: String = "points"
    ) throws -> String {
        try run(DescriptionPass(carrier: carrier, cyrillic: cyrillic), on: stock, in: file)
    }

    func testAnAddressFieldIsSetAheadOfEveryRule() throws {
        var seen: Set<String> = []
        for carrier in BuildRecipe.DescriptionCarrier.allCases {
            guard let field = carrier.tag else { continue }
            let text = try rules(carrier, cyrillic: true)
            XCTAssertTrue(text.hasSuffix(stock))
            XCTAssertTrue(text.contains("description:ru=* { set \(field)='${description:ru}' }"), text)
            XCTAssertTrue(seen.insert(text).inserted, "\(carrier) writes the rules of another")
        }
        XCTAssertGreaterThan(seen.count, 1)
        XCTAssertEqual(try rules(.off, cyrillic: true), stock)
    }

    func testNoFieldIsSetForDescriptionsInTheName() throws {
        XCTAssertEqual(try rules(.inName, cyrillic: true), stock)
    }

    func testAMapWithoutCyrillicTakesTheEnglishTextAndNoRussian() throws {
        let latin = try rules(.street, cyrillic: false)
        XCTAssertTrue(latin.contains("description:en=* { set "), latin)
        XCTAssertTrue(latin.contains("description=* & description:en!=* { set "), latin)
        XCTAssertFalse(latin.contains("description:ru"), latin)
        XCTAssertTrue(
            try rules(.street, cyrillic: true).contains("description:en=* & description:ru!=* & description!=* { set ")
        )
    }
}
