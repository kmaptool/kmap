import XCTest

@testable import kmap

/// Commands are read by the key pressed, whatever the layout.
final class KeyboardLayoutTests: XCTestCase {
    func testTheRussianLayoutGivesTheLatinKeys() {
        XCTAssertEqual(Keys.latin("о"), "j")
        XCTAssertEqual(Keys.latin("Л"), "k", "a capital too")
        XCTAssertEqual(Keys.latin("н"), "y")
        XCTAssertEqual(Keys.latin("."), "/", "the slash key opens search")
        XCTAssertEqual(Keys.latin("x"), "x")
    }
}
