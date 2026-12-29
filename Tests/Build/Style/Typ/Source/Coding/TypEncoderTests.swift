import XCTest

@testable import kmap

final class TypEncoderTests: XCTestCase {
    /// UTF-8 is declared in the first line, or mkgmap reads the file by its CodePage line.
    func testWrittenBackTheTextSaysItIsUTF8() {
        let plain = "[_id]\nCodePage=1251\n[end]"
        XCTAssertTrue(TypEncoder.declaringUTF8(plain).hasPrefix(TypEncoder.codingLine + "\n[_id]"))
        let already = TypEncoder.codingLine + "\n" + plain
        XCTAssertEqual(TypEncoder.declaringUTF8(already), already)
        let other = "; -*- coding: cp1251 -*-\r\n" + "[_id]\r\n[end]"
        XCTAssertEqual(TypEncoder.declaringUTF8(other), TypEncoder.codingLine + "\r\n[_id]\r\n[end]")
    }

    func testATextInAPageKmapCannotReadGoesBackByteForByte() {
        // cp1257, the Baltic page, has no table in kmap.
        let bytes: [UInt8] =
            Array("[_id]\r\nCodePage=1257\r\n[end]\r\n[_polygon]\r\nType=0x01\r\nString=0x04,".utf8)
            + [0xC1, 0xE0, 0xEB, 0xF8] + Array("\r\n[end]\r\n".utf8)
        let read = TypText(decoding: bytes)
        XCTAssertTrue(read.byteForByte)
        XCTAssertEqual([UInt8](TypEncoder.bytes(of: read.text, byteForByte: true)), bytes)
        XCTAssertEqual(
            [UInt8](TypEncoder.bytes(of: read.text, declaring: true, byteForByte: true)),
            bytes,
            "an import keeps it as it came"
        )
        // The rest keeps its bytes. A character outside the page is `?`.
        let added = read.text + "String=0x19,\u{41B}\r\n"
        let written = [UInt8](TypEncoder.bytes(of: added, declaring: true, byteForByte: true))
        XCTAssertEqual(Array(written.prefix(bytes.count)), bytes)
        XCTAssertEqual(Array(written.suffix(3)), Array("?\r\n".utf8))
    }

    /// A file with a charset without a table stays as it was.
    func testACharsetKmapCannotReadKeepsItsBytesAndItsLine() {
        let bytes: [UInt8] = Array("; -*- coding: koi8-r -*-\nString=0x19,".utf8) + [0xEC, 0xC5, 0xD3, 0x0A]
        let read = TypText(decoding: bytes)
        XCTAssertTrue(read.byteForByte)
        XCTAssertEqual([UInt8](TypEncoder.bytes(of: read.text, declaring: true, byteForByte: true)), bytes)
    }

    func testATextKmapCanReadIsStillWrittenAsUTF8() {
        let read = TypText(decoding: Array("CodePage=1251\nString=0x19,".utf8) + [0xCB, 0xE5, 0xF1])
        XCTAssertFalse(read.byteForByte)
        let written = String(decoding: TypEncoder.bytes(of: read.text), as: UTF8.self)
        XCTAssertTrue(written.contains("\u{41B}\u{435}\u{441}"))
        XCTAssertTrue(written.lowercased().contains("coding: utf-8"), written)
        let said = Array("; -*- coding: utf-8 -*-\nCodePage=1257\nString=0x04,\u{E9}".utf8)
        XCTAssertFalse(TypText(decoding: said).byteForByte)
        XCTAssertFalse(
            TypText(decoding: Array("CodePage=1257\nString=0x04,plain".utf8)).byteForByte,
            "ASCII reads alike anywhere"
        )
    }
}
