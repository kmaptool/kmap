import XCTest

@testable import kmap

final class PaddedTextTests: XCTestCase {
    func testPaddingCountsCharacters() {
        XCTAssertEqual("ab".padded(to: 4), "ab  ")
        XCTAssertEqual("👨‍👩‍👧".padded(to: 3), "👨‍👩‍👧  ")
        XCTAssertEqual("long".padded(to: 2), "long", "never cut")
    }
}
