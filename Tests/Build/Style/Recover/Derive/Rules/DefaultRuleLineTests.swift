import XCTest

@testable import kmap

final class DefaultRuleLineTests: XCTestCase {
    func testALineRewritesKeepingItsWidth() throws {
        let line = try XCTUnwrap(
            DefaultRuleLine(
                file: "points",
                text: "place=hamlet & name=* [0x0b00 resolution 24]"
            )
        )
        XCTAssertTrue(line.emits(0x0b00))
        XCTAssertEqual(
            line.rewritten(to: 0x2a00),
            "place=hamlet & name=* [0x2a00 resolution 24]",
            "the token keeps its four digits"
        )
        XCTAssertEqual(
            line.rewritten(to: 0x900),
            "place=hamlet & name=* [0x0900 resolution 24]",
            "a shorter code is padded, not shrunk"
        )
    }
}
