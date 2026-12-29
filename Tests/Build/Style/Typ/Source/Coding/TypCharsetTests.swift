import XCTest

@testable import kmap

final class TypCharsetTests: XCTestCase {
    /// `CodePage=cp1251` is the name in Java.
    func testACodePageNamedAsJavaNamesItIsRead() {
        var bytes = Array("[_id]\nCodePage=cp1251\n[end]\n[_point]\nType=0x2f\nString=0x00,".utf8)
        bytes += [0xE9]
        bytes += Array("\n[end]\n".utf8)
        let text = TypText(decoding: bytes).text
        XCTAssertEqual(TypSource.parse(text).section(.point, 0x2f00)?.labels.first?.text, "\u{0439}")
    }

    /// A tab after the name of the coding is an error of typing. The copy of kmap declares UTF-8.
    func testACodingLineWithATabIsReadByItsName() {
        let bytes = Array("; -*- coding: utf-8\t-*-\n[_point]\nType=0x2f\nString=0x00,\u{0439}\n[end]\n".utf8)
        let decoded = TypText(decoding: bytes)
        XCTAssertFalse(decoded.byteForByte)
        XCTAssertEqual(TypSource.parse(decoded.text).section(.point, 0x2f00)?.labels.first?.text, "\u{0439}")
        XCTAssertTrue(TypEncoder.declaringUTF8(decoded.text).hasPrefix(TypEncoder.codingLine + "\n[_point]"))
    }

    /// The names of Emacs: `utf-8;`, `utf-8-unix`, `latin-1`.
    func testEmacsCharsetNamesAreReadAsMeant() {
        for line in ["; -*- coding: utf-8; mode: text -*-", "; -*- coding: utf-8-unix -*-"] {
            let bytes = Array("\(line)\n[_point]\nType=0x2f\nString=0x00,\u{0439}\n[end]\n".utf8)
            let decoded = TypText(decoding: bytes)
            XCTAssertFalse(decoded.byteForByte, line)
            XCTAssertEqual(TypSource.parse(decoded.text).section(.point, 0x2f00)?.labels.first?.text, "\u{0439}", line)
            XCTAssertTrue(MkgmapCharsetProbe.fails(on: decoded.text), line)
        }
        XCTAssertFalse(TypText(decoding: Array("; -*- coding: latin-1 -*-\n\u{00E9}".utf8)).byteForByte)
        XCTAssertEqual(TypCharset.clean("-*-"), "", "no name at all")
    }
}
