import XCTest

@testable import kmap

final class OperatorPassTests: RuleTestCase {
    private let stock = "operator=* { name '${operator}' }\nbrand=${name}     { delete brand; }\n"

    func testANamedObjectLosesItsOperator() throws {
        let rules = try run(OperatorPass(), on: stock, in: "inc/name")
        XCTAssertTrue(rules.hasPrefix(stock.dropLast()))
        XCTAssertTrue(rules.hasSuffix("\nname=* { delete operator; }\n"))
        XCTAssertEqual(log.snapshot().count, 1)
    }

    func testAChangedIncludeIsSaidAndLeftAlone() throws {
        XCTAssertEqual(try run(OperatorPass(), on: "a=b", in: "inc/name"), "a=b")
        XCTAssertEqual(warnings.count, 1)
    }

    func testAStyleWithoutTheIncludeIsLeftAlone() throws {
        try OperatorPass().apply(to: files, log: log)
        XCTAssertFalse(FileTools.exists(files.url("inc/name")))
        XCTAssertTrue(log.snapshot().isEmpty)
    }
}
