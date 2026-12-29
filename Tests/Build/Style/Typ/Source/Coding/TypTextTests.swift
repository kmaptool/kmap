import XCTest

@testable import kmap

final class TypTextTests: XCTestCase {
    /// TYPViewer saves in the code page of the file.
    func testATextTYPIsReadInItsCodePageWhereItIsNotUTF8() {
        var bytes = Array("[_id]\nCodePage=1251\n[end]\n[_point]\nType=0x2f00\nString=0x04,".utf8)
        bytes += CodePageEncoder.encode("Родник", codePage: 1251) ?? []
        bytes += Array("\n[end]\n".utf8)
        let text = TypText(decoding: bytes).text
        XCTAssertTrue(text.contains("Родник"))
        XCTAssertEqual(TypText(decoding: [0xEF, 0xBB, 0xBF] + Array("Type=0x01".utf8)).text, "Type=0x01")
        // A coding line goes before any CodePage line.
        let coded =
            Array("; -*- coding: cp1251 -*-\nCodePage=1252\nString=0x04,".utf8)
            + (CodePageEncoder.encode("Родник", codePage: 1251) ?? [])
        XCTAssertTrue(TypText(decoding: coded).text.contains("Родник"))
    }

    func testAByteThePageLeavesUndefinedSpoilsOnlyItself() {
        // 0x98 has no character in cp1251.
        let bytes: [UInt8] = Array("CodePage=1251\nString=0x19,".utf8) + [0xCB, 0xE5, 0xF1, 0x98]
        let text = TypText(decoding: bytes).text
        XCTAssertTrue(text.hasSuffix("Лес\u{98}"), text)
    }

    /// UTF-8 with a page that kmap has no table for is written as UTF-8: in single bytes mkgmap
    /// would read it by the page.
    func testUTF8NamingAnUntabledPageIsStillUTF8() {
        let bytes = Array("[_id]\nCodePage=1257\n[end]\nString=0x04,P\u{E4}rnu\n".utf8)
        let read = TypText(decoding: bytes)
        XCTAssertFalse(read.byteForByte)
        let written = String(decoding: TypEncoder.bytes(of: read.text, byteForByte: read.byteForByte), as: UTF8.self)
        XCTAssertTrue(written.hasPrefix(TypEncoder.codingLine), written)
        XCTAssertTrue(written.contains("P\u{E4}rnu"))
    }

    /// A CodePage line with a note behind it: the text is decoded in the page of the parse.
    func testACodePageWithANoteBehindItReadsAlikeBothWays() {
        var bytes = Array("[_id]\nCodePage=1251 ; cyrillic\n[end]\n[_point]\nType=0x2f\nString=0x00,".utf8)
        bytes += [0xE9]
        bytes += Array("\n[end]\n".utf8)
        let text = TypText(decoding: bytes).text
        XCTAssertEqual(TypSource.parse(text).codePage, 1251)
        XCTAssertEqual(TypSource.parse(text).section(.point, 0x2f00)?.labels.first?.text, "\u{0439}")
    }

    /// mkgmap takes the first coding line.
    func testTheFirstCodingLineIsTheOneMkgmapTakes() {
        let text = "; -*- coding: cp1251\t-*-\n; -*- coding: utf-8 -*-\n[_id]\n[end]"
        XCTAssertNotEqual(TypEncoder.declaringUTF8(text), text)
    }

    /// Bytes of UTF-8 under a name unknown to Java are read as UTF-8. A name that can be corrected
    /// keeps its charset, as short text may be valid UTF-8 too.
    func testOnlyAnUnmendableNameOverUTF8IsReadAsUTF8() {
        func decoded(_ name: String, _ label: [UInt8]) -> (String?, Bool) {
            let bytes =
                Array("; -*- coding: \(name) -*-\n[_point]\nType=0x2f\nString=0x00,".utf8) + label
                + Array("\n[end]\n".utf8)
            let read = TypText(decoding: bytes)
            return (TypSource.parse(read.text).section(.point, 0x2f00)?.labels.first?.text, read.byteForByte)
        }
        XCTAssertEqual(decoded("iso-8859-14", Array("\u{0141}\u{0105}ka".utf8)).0, "\u{0141}\u{0105}ka")
        XCTAssertTrue(decoded("latin-2", [0xC3, 0xA1]).1, "Latin-2 bytes, kept as they are")
        XCTAssertEqual(TypCharset.clean("iso8859_16"), "iso-8859-16")
        XCTAssertEqual(TypCharset.clean("latin-0"), "iso-8859-15")
        XCTAssertFalse(MkgmapCharsetProbe.fails(on: "; -*- coding: latin-9 -*-\n[_id]\n[end]"), "Java reads it")
    }

    /// The coding line is read in line 2 at any length of line 1.
    func testACodingLineAfterALongFirstLineIsRead() {
        let first = "; " + String(repeating: "x", count: 600) + "\n"
        let bytes =
            Array((first + "; -*- coding: cp1251 -*-\n[_point]\nType=0x2f\nString=0x00,").utf8) + [0xE9]
            + Array("\n[end]\n".utf8)
        XCTAssertEqual(
            TypSource.parse(TypText(decoding: bytes).text).section(.point, 0x2f00)?.labels.first?.text,
            "\u{0439}"
        )
    }
}
