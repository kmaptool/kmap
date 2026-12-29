import XCTest

@testable import kmap

final class CodePageTests: XCTestCase {
    func testTheDeviceCodepagesAreKnownByName() {
        XCTAssertEqual(CodePage.named("cp1250"), 1250)
        XCTAssertEqual(CodePage.named("cp1251"), 1251)
        XCTAssertEqual(CodePage.named("cp1253"), 1253)
        XCTAssertEqual(CodePage.named("cp1254"), 1254)
        XCTAssertEqual(CodePage.named("utf8"), CodePage.utf8)
        XCTAssertEqual(CodePage.named("utf-8"), CodePage.utf8)
        // As in `--code-page`, and in capitals.
        XCTAssertEqual(CodePage.named("1251"), 1251)
        XCTAssertEqual(CodePage.named("CP1251"), 1251)
        XCTAssertEqual(CodePage.named("cp1252"), 1252)
        // A page without a table is refused, not replaced by the western European one.
        XCTAssertNil(CodePage.named("whatever"))
        XCTAssertNil(CodePage.named("cp1255"))
    }
}
