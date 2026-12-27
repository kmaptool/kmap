import XCTest

@testable import kmap

final class ZoomRuleScanTests: XCTestCase {
    func testABracketInARegularExpressionIsNoType() throws {
        let line = "highway=via_ferrata & via_ferrata_scale ~ '2[+-]?' [0x2b resolution 20]"
        let rule = try XCTUnwrap(ZoomRuleScan.rules(in: ["a=b [0x01 resolution 24]", line]).last)
        XCTAssertEqual(rule.condition, "highway=via_ferrata & via_ferrata_scale ~ '2[+-]?'")
        XCTAssertEqual(rule.type, "[0x2b resolution 20]")
        XCTAssertEqual(String(line[rule.typeRange]), rule.type)
    }
}
