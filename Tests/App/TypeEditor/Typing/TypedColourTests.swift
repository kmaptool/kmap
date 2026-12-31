import XCTest

@testable import kmap

final class TypedColourTests: XCTestCase {
    /// As for a saved colour: an alpha of 0 is no colour, and a full one is dropped.
    func testATypedColourIsReadAsTheSavedOne() throws {
        for (text, value) in [
            ("aabbcc", "#AABBCC"), (" #aabbcc ", "#AABBCC"), ("#AABBCCFF", "#AABBCC"), ("#aabbcc80", "#AABBCC80"),
            ("#aabbcc00", nil), ("none", nil), (t("none"), nil)
        ] as [(String, String?)] {
            XCTAssertEqual(try XCTUnwrap(TypedColour(text), text).value, value, text)
        }
        for text in ["", "#aabb", "red"] { XCTAssertNil(TypedColour(text), text) }
    }
}
