import XCTest

@testable import kmap

final class TypedKeysTests: XCTestCase {
    func testTheKeysThatType() {
        var text = ""
        XCTAssertTrue(text.type(.backspace))
        XCTAssertTrue(text.type(.char("a")))
        XCTAssertTrue(text.type(.paste("b\r\nc\n")))
        XCTAssertEqual(text, "abc")
        XCTAssertTrue(text.type(.backspace))
        XCTAssertFalse(text.type(.enter))
        XCTAssertFalse(text.type(.tab))
        XCTAssertEqual(text, "ab")
    }
}
