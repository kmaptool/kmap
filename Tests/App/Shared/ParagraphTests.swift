import XCTest

@testable import kmap

final class ParagraphTests: XCTestCase {
    private func drawn(_ text: String, rows: Int) -> (text: String, next: Int) {
        let surface = Surface(), style = Theme().base
        surface.resize(8, 5)
        let next = Paragraph.draw(surface, text, x: 0, y: 1, width: 8, style: style, maxY: 1 + rows)
        return (surface.asText().split(separator: "\n").joined(separator: "|"), next)
    }

    func testACutTextEndsInAnEllipsis() {
        XCTAssertEqual(drawn("one two three", rows: 3).text, "one two|three")
        let cut = drawn("one two three", rows: 1)
        XCTAssertEqual(cut.text, "one two…")
        XCTAssertEqual(cut.next, 2)
        XCTAssertEqual(drawn("abcdefgh three", rows: 1).text, "abcdefg…")
        XCTAssertEqual(drawn("one", rows: 0).next, 1)
        XCTAssertEqual(drawn("one\ntwo\n", rows: 2).text, "one|two", "only an empty line is left out")
    }
}
