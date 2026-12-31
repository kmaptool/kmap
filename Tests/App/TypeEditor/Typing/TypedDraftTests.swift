import XCTest

@testable import kmap

final class TypedDraftTests: XCTestCase {
    private func take(_ keys: KeyEvent..., in draft: inout TypedDraft, colours: [String]? = nil) -> TypedDraftOutcome {
        keys.reduce(.typing) { draft.take($1, colours: colours) }
    }

    /// A copied line ends in a line break, also in that of Windows.
    func testAPastedLineIsOne() {
        var draft = TypedDraft()
        _ = take(.char("a"), .paste("b\r\n"), .paste("c\n"), .paste("de"), .backspace, in: &draft)
        XCTAssertEqual(draft.text, "abcd")
    }

    func testTheTextStaysAfterEnter() {
        var draft = TypedDraft(text: "ab")
        XCTAssertEqual(take(.enter, in: &draft), .accepted)
        XCTAssertEqual(draft.text, "ab", "it may be refused and corrected")
        XCTAssertEqual(take(.esc, in: &draft), .cancelled)
        XCTAssertEqual(take(.ctrl("c"), in: &draft), .quit)
    }

    func testThePickerIsOfferedForAColourOnly() {
        var draft = TypedDraft(text: "#112233")
        _ = take(.ctrl("p"), in: &draft)
        XCTAssertNil(draft.picker)
        XCTAssertFalse(draft.hints(isColour: false).contains { $0.key == "^P" })
        XCTAssertTrue(draft.hints(isColour: true).contains { $0.key == "^P" })

        XCTAssertEqual(take(.ctrl("p"), in: &draft, colours: ["#445566"]), .typing)
        XCTAssertNotNil(draft.picker)
        XCTAssertEqual(take(.esc, in: &draft), .typing, "back to the typing")
        XCTAssertNil(draft.picker)
        XCTAssertEqual(draft.text, "#112233")
    }
}
