import XCTest

@testable import kmap

final class ProductNameTests: RecipeTestCase {
    func testAMapNameIsPrintableASCIIWithinTheLimit() {
        // The header is ASCII, and a transliteration could be over the limit.
        for name in ["", "Lorem Ipsum Map", "A", "Map (2), v.1 & more", String(repeating: "x", count: 30)] {
            XCTAssertTrue(ProductName.isValid(name), name)
        }
        for name in [
            String(repeating: "x", count: 31), "Карта", "café", " Map", "Map ", "---", "Map\tname", " ",
            // Not for a Windows command line or a terminal.
            "Map \"x\"", "a\\b", "50%", "a$b", "Map\u{1B}[31m"
        ] {
            XCTAssertFalse(ProductName.isValid(name), name)
        }
    }

    func testARefusalSaysTheLimitAndNeverRepeatsWhatWasTyped() throws {
        let poem = String(repeating: "Lorem ipsum dolor sit amet ", count: 20)
        let long = try XCTUnwrap(ProductName.refusal(of: poem))
        XCTAssertTrue(long.contains("is \(poem.count) characters long"), long)
        XCTAssertTrue(long.contains("the limit is \(ProductName.limit)"), long)
        XCTAssertFalse(long.contains("Lorem"), long)
        let escape = try XCTUnwrap(ProductName.refusal(of: "Map\u{1B}[31m"))
        XCTAssertTrue(escape.contains("U+001B"), escape)
        XCTAssertFalse(escape.contains("\u{1B}"), escape)
        // 1 code for a character with many marks.
        let marks = try XCTUnwrap(
            ProductName.refusal(of: "a" + String(repeating: "\u{0301}", count: 10_000))
        )
        XCTAssertLessThan(marks.count, 200, marks)
        XCTAssertEqual(ProductName.refusal(of: "---"), "needs a letter or a digit")
        XCTAssertNil(ProductName.refusal(of: "Lorem Ipsum Map"))
    }
}
