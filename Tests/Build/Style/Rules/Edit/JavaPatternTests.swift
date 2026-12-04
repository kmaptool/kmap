import XCTest

@testable import kmap

final class JavaPatternTests: XCTestCase {
    func testAPatternOfATextMatchesOnlyThatText() {
        let text = "St. Mary's (old) 3-a"
        let pattern = "^" + JavaPattern.literal(text) + "$"
        XCTAssertNotNil(text.range(of: pattern, options: .regularExpression))
        XCTAssertNil("Stx Mary's (old) 3-a".range(of: pattern, options: .regularExpression))
    }

    func testANameSaysAWordThatStartsWithTheStem() {
        XCTAssertEqual(JavaPattern.nameSaying("well"), "name ~ '(?iuU).*\\bwell.*'")
    }
}
