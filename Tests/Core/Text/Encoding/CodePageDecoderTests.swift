import XCTest

@testable import kmap

final class CodePageDecoderTests: XCTestCase {
    /// A Cyrillic name of 6 letters as Windows-1251.
    private let moscow1251: [UInt8] = [0xCC, 0xEE, 0xF1, 0xEA, 0xE2, 0xE0]

    func testCyrillicDecodesAsCyrillic() {
        XCTAssertEqual(CodePageDecoder.decode(moscow1251, codePage: 1251), "Москва")
    }

    func testTheSameBytesUnderTheWrongPageAreTheSymptomThatGivesItAway() {
        // Not an error: the text of a wrong page only reads as damaged.
        XCTAssertEqual(CodePageDecoder.decode(moscow1251, codePage: 1252), "Ìîñêâà")
    }

    func testAsciiIsTheSameInEveryPage() {
        let ascii = (0..<0x80).map { UInt8($0) }
        let expected = String(String.UnicodeScalarView(ascii.map { UnicodeScalar($0) }))
        for page in CodePage.supported {
            XCTAssertEqual(CodePageDecoder.decode(ascii, codePage: page), expected, "in \(page)")
        }
    }

    func testTheCharactersEachPageExistsFor() {
        // 1 letter per page that no other page in the set has at that byte.
        XCTAssertEqual(CodePageDecoder.decode([0xE8], codePage: 1250), "č")
        XCTAssertEqual(CodePageDecoder.decode([0xE8], codePage: 1251), "и")
        XCTAssertEqual(CodePageDecoder.decode([0xE8], codePage: 1252), "è")
        XCTAssertEqual(CodePageDecoder.decode([0xE8], codePage: 1253), "θ")
        XCTAssertEqual(CodePageDecoder.decode([0xE8], codePage: 1254), "è")
        // Turkish 1254 differs from 1252 in 6 places; 0xDD is 1 of them.
        XCTAssertEqual(CodePageDecoder.decode([0xDD], codePage: 1254), "İ")
        XCTAssertEqual(CodePageDecoder.decode([0xDD], codePage: 1252), "Ý")
    }

    func testTheEuroSignIsWhereEachPagePutsItAndNotWhereItIsAssumedToBe() {
        // 0x80 in 4 of the 5, and 0x88 in 1251, which has U+0402 at 0x80.
        for page in [1250, 1252, 1253, 1254] {
            XCTAssertEqual(CodePageDecoder.decode([0x80], codePage: page), "€", "in \(page)")
        }
        XCTAssertEqual(CodePageDecoder.decode([0x88], codePage: 1251), "€")
        XCTAssertEqual(CodePageDecoder.decode([0x80], codePage: 1251), "Ђ")
    }

    func testAByteWithNoCharacterInThePageRefusesTheWholeString() {
        // 0x98 is not in 1251. A replacement character would pass for a decoded name.
        XCTAssertNil(CodePageDecoder.decode([0x41, 0x98, 0x42], codePage: 1251))
        XCTAssertNil(CodePageDecoder.decode([0x81], codePage: 1252))
        XCTAssertNil(CodePageDecoder.decode([0xFF], codePage: 1253))
    }

    func testTheLenientDecodeFallsBackToLatinOneRatherThanToNothing() {
        // A label that cannot be decoded is still shown.
        XCTAssertEqual(CodePageDecoder.decodeLenient([0x41, 0x98, 0x42], codePage: 1251), "A\u{98}B")
        XCTAssertEqual(CodePageDecoder.decodeLenient(moscow1251, codePage: 1251), "Москва")
    }

    func testAPageWithNoTableIsReadAsLatinOne() {
        XCTAssertEqual(CodePageDecoder.decode(moscow1251, codePage: 0), "Ìîñêâà")
        XCTAssertEqual(CodePageDecoder.decode(moscow1251, codePage: 932), "Ìîñêâà")
    }

    func testUtf8IsAPageToo() {
        XCTAssertEqual(CodePageDecoder.decode(Array("Москва".utf8), codePage: CodePage.utf8), "Москва")
        XCTAssertNil(CodePageDecoder.decode([0xC3, 0x28], codePage: CodePage.utf8), "not valid UTF-8")
    }

    func testAnEmptyRunOfBytesIsAnEmptyString() {
        for page in CodePage.supported + [0, CodePage.utf8] {
            XCTAssertEqual(CodePageDecoder.decode([], codePage: page), "", "in \(page)")
        }
    }

    #if canImport(Darwin)
    func testEveryByteOfEveryPageDecodesTheWayFoundationDoes() {
        // Every byte of every page.
        let pages: [(Int, String.Encoding)] = [
            (1250, .windowsCP1250), (1251, .windowsCP1251), (1252, .windowsCP1252),
            (1253, .windowsCP1253), (1254, .windowsCP1254)
        ]
        for (page, encoding) in pages {
            for byte in 0...255 {
                let bytes = [UInt8(byte)]
                XCTAssertEqual(
                    CodePageDecoder.decode(bytes, codePage: page),
                    String(bytes: bytes, encoding: encoding),
                    "byte 0x\(String(format: "%02X", byte)) in \(page)"
                )
            }
        }
    }
    #endif
}
