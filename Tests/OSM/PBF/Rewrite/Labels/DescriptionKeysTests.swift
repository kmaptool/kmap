import XCTest

@testable import kmap

final class DescriptionKeysTests: XCTestCase {
    func testTheLanguageIsFirstAndEnglishLast() {
        XCTAssertEqual(DescriptionKeys.order(language: "ru"), ["description:ru", "description", "description:en"])
        XCTAssertEqual(DescriptionKeys.order(language: "en"), ["description:en", "description"])
    }
}
