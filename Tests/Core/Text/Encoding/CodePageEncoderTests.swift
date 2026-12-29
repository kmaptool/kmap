import XCTest

@testable import kmap

final class CodePageEncoderTests: XCTestCase {
    func testEveryPageRoundTripsEveryByteItDefines() {
        for page in CodePage.supported {
            for byte in 0...255 {
                guard let text = CodePageDecoder.decode([UInt8(byte)], codePage: page) else { continue }
                XCTAssertEqual(
                    CodePageEncoder.encode(text, codePage: page),
                    [UInt8(byte)],
                    "byte 0x\(String(byte, radix: 16)) in \(page)"
                )
            }
        }
    }

    func testACharacterThePageCannotHoldIsRefusedOrMarked() {
        XCTAssertNil(CodePageEncoder.encode("Москва", codePage: 1252))
        XCTAssertEqual(
            CodePageEncoder.encode("Москва", codePage: 1252, lossy: true),
            Array(repeating: 0x3F, count: 6)
        )
        XCTAssertEqual(CodePageEncoder.encode("a☃b", codePage: 1251, lossy: true), [0x61, 0x3F, 0x62])
    }

    func testAccentsWrittenAsTwoScalarsStillFitAPageThatHasThem() {
        // An accented letter may be a letter and a combining mark, which 1252 lacks. The encoder
        // composes first.
        let decomposed = "Cre\u{301}che"
        XCTAssertEqual(
            CodePageEncoder.encode(decomposed, codePage: 1252),
            [0x43, 0x72, 0xE9, 0x63, 0x68, 0x65]
        )
    }

    func testUtf8EncodesAsUtf8() {
        XCTAssertEqual(CodePageEncoder.encode("Москва", codePage: CodePage.utf8), Array("Москва".utf8))
    }

    #if canImport(Darwin)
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
                    CodePageEncoder.encode(text, codePage: page),
                    theirs,
                    "U+\(String(format: "%04X", text.unicodeScalars.first!.value)) in \(page)"
                )
            }
        }
    }
    #endif

    #if canImport(Darwin)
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
                    CodePageEncoder.encode(name, codePage: page),
                    name.data(using: encoding).map(Array.init),
                    "\"\(name)\" strict in \(page)"
                )
                XCTAssertEqual(
                    CodePageEncoder.encode(name, codePage: page, lossy: true),
                    name.data(using: encoding, allowLossyConversion: true)
                        .map(Array.init),
                    "\"\(name)\" lossy in \(page)"
                )
            }
        }
    }
    #endif

    func testACyrillicNameIsWrittenAsCyrillicBytesAndNotAsNothing() {
        let bytes = CodePageEncoder.encode("Серна", codePage: 1251, lossy: true)
        XCTAssertEqual(bytes, [0xD1, 0xE5, 0xF0, 0xED, 0xE0])
    }

    func testANameThePageCannotSpellBecomesQuestionMarksRatherThanDisappearing() {
        XCTAssertEqual(
            CodePageEncoder.encode("Серна", codePage: 1252, lossy: true),
            Array(repeating: 0x3F, count: 5)
        )
        XCTAssertNil(CodePageEncoder.encode("Серна", codePage: 1252, lossy: false))
    }
}
