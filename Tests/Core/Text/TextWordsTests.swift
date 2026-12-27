import XCTest

@testable import kmap

final class TextWordsTests: XCTestCase {
    func testAPartIsOfWholeWordsInARow() {
        func isPart(_ part: String, _ whole: String) -> Bool { TextWords(part).isPart(of: TextWords(whole)) }
        XCTAssertTrue(isPart("spring", "Holy Spring"))
        XCTAssertTrue(isPart("\u{AB}Holy  spring\u{BB}.", "The Holy Spring"))
        XCTAssertFalse(isPart("Holy Spring", "Spring"))
        XCTAssertFalse(isPart("closed", "Closedown Beach"))
        XCTAssertFalse(isPart("the spring", "The Holy Spring"))
    }

    func testPunctuationAloneIsNoWord() {
        XCTAssertTrue(TextWords(" - ").isEmpty)
        XCTAssertEqual(TextWords("a-b") + TextWords("C 1"), TextWords("a b c 1"))
    }
}
