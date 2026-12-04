import XCTest

@testable import kmap

final class AddressPassTests: RuleTestCase {
    func testAnAddressIsFilledInWhereThereIsNoneAfterAllOtherRules() throws {
        for file in RuleFiles.drawing {
            let rules = try run(AddressPass(), on: "a=b\n<finalize>\n", in: file)
            XCTAssertTrue(rules.hasPrefix("a=b\n<finalize>\n"))
            let added = rules.components(separatedBy: "\n").filter { $0.contains("{ set ") }
            XCTAssertEqual(added.count, 7)
            XCTAssertTrue(added.allSatisfy { $0.hasPrefix("mkgmap:city!=*") || $0.hasPrefix("mkgmap:region!=*") })
            XCTAssertTrue(added[0].contains("admin_level8"), "the municipality first")
        }
    }

    func testAStyleWithoutRulesIsNotSaidToBeChanged() throws {
        try AddressPass().apply(to: files, log: log)
        XCTAssertTrue(log.snapshot().isEmpty)
    }
}
