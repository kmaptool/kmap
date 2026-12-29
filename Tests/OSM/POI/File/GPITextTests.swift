import XCTest

@testable import kmap

final class GPITextTests: XCTestCase {
    private func text(_ text: String, _ codePage: Int) -> String {
        CodePageDecoder.decodeLenient(GPIText(codePage: codePage).bytes(of: text), codePage: codePage)
    }

    func testALetterTheCodePageDoesNotHaveIsAQuestionMark() {
        XCTAssertEqual(GPIText(codePage: 1252).bytes(of: "a\u{10D6}"), Array("a?".utf8))
        XCTAssertEqual(GPIText(codePage: 1251).bytes(of: "a\u{416}"), [0x61, 0xC6])
    }

    func testALatinLetterIsWrittenWithoutItsMarks() {
        XCTAssertEqual(text("Caf\u{e9} Pi\u{105}tki, Go\u{142}dap", 1251), "Cafe Piatki, Goldap")
        XCTAssertEqual(text("Stra\u{df}e \u{d8}st, \u{fb01}ord", 1251), "Strasse Ost, fiord")
        XCTAssertEqual(text("Caf\u{e9}", 1252), "Caf\u{e9}", "the page has it")
        XCTAssertEqual(text("Caf\u{e9}", CodePage.utf8), "Caf\u{e9}")
        XCTAssertEqual(text("\u{439}", 1251), "\u{439}", "a letter of its own")
        // As on a map.
        XCTAssertEqual(
            text("\u{49A}\u{430}\u{43B}\u{49B}\u{430}\u{43C}\u{430}\u{43D}", 1251),
            "K'\u{430}\u{43B}k'\u{430}\u{43C}\u{430}\u{43D}"
        )
        XCTAssertEqual(text("Bona N\u{b4}Goni", 1251), "Bona N'Goni", "an accent alone")
        XCTAssertEqual(text("3 \u{d7} 2\u{bd} \u{2033}", 1251), "3 x 21/2 ''")
    }

    /// Without its stroke a sign has the opposite meaning.
    func testASignIsNotWrittenWithoutItsMarks() {
        XCTAssertEqual(text("a \u{2260} b", 1251), "a ? b")
        XCTAssertEqual(text("a \u{2270} b", 1252), "a ? b")
        XCTAssertEqual(text("\u{a9}\u{fe0f}", 1251), "\u{a9}", "a mark of its look alone")
    }

    /// Legible, but never chosen as the text.
    func testCyrillicInALatinTextIsInLatinLetters() {
        let mixed = "Full name: \u{41A}\u{430}\u{436}\u{438}\u{439}"
        XCTAssertEqual(text(mixed, 1252).prefix(13), "Full name: Ka")
        XCTAssertFalse(text(mixed, 1252).contains("?"))
        XCTAssertEqual(GPIText(codePage: 1252).readable(of: ["\u{41A}\u{430}\u{436}", "Hill"]), "Hill")
    }

    func testATextTooLongIsCutAfterAWholeCharacter() {
        let long = String(repeating: "\u{416}", count: 40_000)
        XCTAssertEqual(GPIText(codePage: 1251).bytes(of: long).count, 40_000)
        let cut = GPIText(codePage: CodePage.utf8).bytes(of: long)
        XCTAssertEqual(cut, Array(String(repeating: "\u{416}", count: 32_767).utf8))
        XCTAssertEqual(GPIText(codePage: 1251).bytes(of: long + long).count, GPIText.mostBytes)
    }

    func testTheFirstTextWithEveryLetterIsTaken() {
        let page = GPIText(codePage: 1252), partly = "Hill \u{416}"
        XCTAssertEqual(page.readable(of: ["\u{416}", partly, " Hill 7 "]), "Hill 7")
        XCTAssertEqual(page.readable(of: ["\u{416}", partly]), partly)
        XCTAssertNil(page.readable(of: ["\u{416}", "", " ", "\u{2605}"]))
        // Numbers and a single letter make no text of question marks readable.
        XCTAssertNil(page.readable(of: ["\u{416}\u{416} 12", "\u{416}\u{416}\u{416} a", "12 \u{416}"]))
        XCTAssertEqual(page.readable(of: ["12"]), "12")
        // Half of the letters are not most.
        XCTAssertNil(page.readable(of: ["ab \u{416}\u{416}"]))
        XCTAssertEqual(page.readable(of: ["abc \u{416}\u{416}"]), "abc \u{416}\u{416}")
    }

    /// As in the labels of the map.
    func testEmojiAreLeftOut() {
        XCTAssertEqual(GPIText(codePage: 1252).readable(of: ["Caf\u{e9} \u{1F600}"]), "Caf\u{e9}")
        XCTAssertEqual(GPIText(codePage: CodePage.utf8).readable(of: ["Caf\u{e9} \u{1F600}"]), "Caf\u{e9} \u{1F600}")
    }
}
