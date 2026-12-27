import XCTest

@testable import kmap

/// The single-byte Windows code pages. The last tests compare every byte of every page with
/// Foundation, on Apple platforms only, as no other has a second implementation.
final class CodePageTests: XCTestCase {
    /// A Cyrillic name of 6 letters as Windows-1251.
    private let moscow1251: [UInt8] = [0xCC, 0xEE, 0xF1, 0xEA, 0xE2, 0xE0]

    // MARK: Decoding

    func testCyrillicDecodesAsCyrillic() {
        XCTAssertEqual(CodePage.decode(moscow1251, codePage: 1251), "Москва")
    }

    func testTheSameBytesUnderTheWrongPageAreTheSymptomThatGivesItAway() {
        // Not an error: the text of a wrong page only reads as damaged.
        XCTAssertEqual(CodePage.decode(moscow1251, codePage: 1252), "Ìîñêâà")
    }

    func testAsciiIsTheSameInEveryPage() {
        let ascii = (0..<0x80).map { UInt8($0) }
        let expected = String(String.UnicodeScalarView(ascii.map { UnicodeScalar($0) }))
        for page in CodePage.supported {
            XCTAssertEqual(CodePage.decode(ascii, codePage: page), expected, "in \(page)")
        }
    }

    func testTheCharactersEachPageExistsFor() {
        // 1 letter per page that no other page in the set has at that byte.
        XCTAssertEqual(CodePage.decode([0xE8], codePage: 1250), "č")
        XCTAssertEqual(CodePage.decode([0xE8], codePage: 1251), "и")
        XCTAssertEqual(CodePage.decode([0xE8], codePage: 1252), "è")
        XCTAssertEqual(CodePage.decode([0xE8], codePage: 1253), "θ")
        XCTAssertEqual(CodePage.decode([0xE8], codePage: 1254), "è")
        // Turkish 1254 differs from 1252 in 6 places; 0xDD is 1 of them.
        XCTAssertEqual(CodePage.decode([0xDD], codePage: 1254), "İ")
        XCTAssertEqual(CodePage.decode([0xDD], codePage: 1252), "Ý")
    }

    func testTheEuroSignIsWhereEachPagePutsItAndNotWhereItIsAssumedToBe() {
        // 0x80 in 4 of the 5, and 0x88 in 1251, which has U+0402 at 0x80.
        for page in [1250, 1252, 1253, 1254] {
            XCTAssertEqual(CodePage.decode([0x80], codePage: page), "€", "in \(page)")
        }
        XCTAssertEqual(CodePage.decode([0x88], codePage: 1251), "€")
        XCTAssertEqual(CodePage.decode([0x80], codePage: 1251), "Ђ")
    }

    func testAByteWithNoCharacterInThePageRefusesTheWholeString() {
        // 0x98 is not in 1251. A replacement character would pass for a decoded name.
        XCTAssertNil(CodePage.decode([0x41, 0x98, 0x42], codePage: 1251))
        XCTAssertNil(CodePage.decode([0x81], codePage: 1252))
        XCTAssertNil(CodePage.decode([0xFF], codePage: 1253))
    }

    func testTheLenientDecodeFallsBackToLatinOneRatherThanToNothing() {
        // A label that cannot be decoded is still shown.
        XCTAssertEqual(CodePage.decodeLenient([0x41, 0x98, 0x42], codePage: 1251), "A\u{98}B")
        XCTAssertEqual(CodePage.decodeLenient(moscow1251, codePage: 1251), "Москва")
    }

    func testAPageWithNoTableIsReadAsLatinOne() {
        XCTAssertEqual(CodePage.decode(moscow1251, codePage: 0), "Ìîñêâà")
        XCTAssertEqual(CodePage.decode(moscow1251, codePage: 932), "Ìîñêâà")
    }

    func testUtf8IsAPageToo() {
        XCTAssertEqual(CodePage.decode(Array("Москва".utf8), codePage: CodePage.utf8), "Москва")
        XCTAssertNil(CodePage.decode([0xC3, 0x28], codePage: CodePage.utf8), "not valid UTF-8")
    }

    func testAnEmptyRunOfBytesIsAnEmptyString() {
        for page in CodePage.supported + [0, CodePage.utf8] {
            XCTAssertEqual(CodePage.decode([], codePage: page), "", "in \(page)")
        }
    }

    // MARK: Encoding

    func testEveryPageRoundTripsEveryByteItDefines() {
        for page in CodePage.supported {
            for byte in 0...255 {
                guard let text = CodePage.decode([UInt8(byte)], codePage: page) else { continue }
                XCTAssertEqual(
                    CodePage.encode(text, codePage: page),
                    [UInt8(byte)],
                    "byte 0x\(String(byte, radix: 16)) in \(page)"
                )
            }
        }
    }

    func testACharacterThePageCannotHoldIsRefusedOrMarked() {
        XCTAssertNil(CodePage.encode("Москва", codePage: 1252))
        XCTAssertEqual(
            CodePage.encode("Москва", codePage: 1252, lossy: true),
            Array(repeating: 0x3F, count: 6)
        )
        XCTAssertEqual(CodePage.encode("a☃b", codePage: 1251, lossy: true), [0x61, 0x3F, 0x62])
    }

    func testAccentsWrittenAsTwoScalarsStillFitAPageThatHasThem() {
        // An accented letter may be a letter and a combining mark, which 1252 lacks. The encoder
        // composes first.
        let decomposed = "Cre\u{301}che"
        XCTAssertEqual(
            CodePage.encode(decomposed, codePage: 1252),
            [0x43, 0x72, 0xE9, 0x63, 0x68, 0x65]
        )
    }

    func testUtf8EncodesAsUtf8() {
        XCTAssertEqual(CodePage.encode("Москва", codePage: CodePage.utf8), Array("Москва".utf8))
    }

    // MARK: Against Foundation

    #if canImport(Darwin)
    func testEveryByteOfEveryPageDecodesTheWayFoundationDoes() {
        // 1280 bytes, all of every page.
        let pages: [(Int, String.Encoding)] = [
            (1250, .windowsCP1250), (1251, .windowsCP1251), (1252, .windowsCP1252),
            (1253, .windowsCP1253), (1254, .windowsCP1254)
        ]
        for (page, encoding) in pages {
            for byte in 0...255 {
                let bytes = [UInt8(byte)]
                XCTAssertEqual(
                    CodePage.decode(bytes, codePage: page),
                    String(bytes: bytes, encoding: encoding),
                    "byte 0x\(String(format: "%02X", byte)) in \(page)"
                )
            }
        }
    }

    func testEveryCharacterOfEveryPageEncodesTheWayFoundationDoes() {
        let pages: [(Int, String.Encoding)] = [
            (1250, .windowsCP1250), (1251, .windowsCP1251), (1252, .windowsCP1252),
            (1253, .windowsCP1253), (1254, .windowsCP1254)
        ]
        for (page, encoding) in pages {
            for byte in 0...255 {
                guard let text = String(bytes: [UInt8(byte)], encoding: encoding) else { continue }
                let theirs = text.data(using: encoding).map(Array.init)
                XCTAssertEqual(
                    CodePage.encode(text, codePage: page),
                    theirs,
                    "U+\(String(format: "%04X", text.unicodeScalars.first!.value)) in \(page)"
                )
            }
        }
    }

    func testRealNamesEncodeTheWayFoundationEncodesThem() {
        let names = [
            "Москва", "Симферополь", "Ялта", "Севастополь",
            "Wien", "Zürich", "Kraków", "Ostrów Wielkopolski",
            "İstanbul", "Şişli", "Αθήνα", "Θεσσαλονίκη",
            "Straße", "Œuvre", "naïve", "señor", "—", "€5"
        ]
        let pages: [(Int, String.Encoding)] = [
            (1250, .windowsCP1250), (1251, .windowsCP1251), (1252, .windowsCP1252),
            (1253, .windowsCP1253), (1254, .windowsCP1254)
        ]
        for (page, encoding) in pages {
            for name in names {
                XCTAssertEqual(
                    CodePage.encode(name, codePage: page),
                    name.data(using: encoding).map(Array.init),
                    "\"\(name)\" strict in \(page)"
                )
                XCTAssertEqual(
                    CodePage.encode(name, codePage: page, lossy: true),
                    name.data(using: encoding, allowLossyConversion: true)
                        .map(Array.init),
                    "\"\(name)\" lossy in \(page)"
                )
            }
        }
    }
    #endif

    func testTheDeviceCodepagesAreKnownByName() {
        XCTAssertEqual(CodePage.named("cp1250"), 1250)
        XCTAssertEqual(CodePage.named("cp1251"), 1251)
        XCTAssertEqual(CodePage.named("cp1253"), 1253)
        XCTAssertEqual(CodePage.named("cp1254"), 1254)
        XCTAssertEqual(CodePage.named("utf8"), CodePage.utf8)
        XCTAssertEqual(CodePage.named("utf-8"), CodePage.utf8)
        // As in `--code-page`, and in capitals.
        XCTAssertEqual(CodePage.named("1251"), 1251)
        XCTAssertEqual(CodePage.named("CP1251"), 1251)
        XCTAssertEqual(CodePage.named("cp1252"), 1252)
        // A page without a table is refused, not replaced by the western European one.
        XCTAssertNil(CodePage.named("whatever"))
        XCTAssertNil(CodePage.named("cp1255"))
    }

    func testACyrillicNameIsWrittenAsCyrillicBytesAndNotAsNothing() {
        let bytes = CodePage.encode("Серна", codePage: 1251, lossy: true)
        XCTAssertEqual(bytes, [0xD1, 0xE5, 0xF0, 0xED, 0xE0])
    }

    func testANameThePageCannotSpellBecomesQuestionMarksRatherThanDisappearing() {
        XCTAssertEqual(
            CodePage.encode("Серна", codePage: 1252, lossy: true),
            Array(repeating: 0x3F, count: 5)
        )
        XCTAssertNil(CodePage.encode("Серна", codePage: 1252, lossy: false))
    }
}
