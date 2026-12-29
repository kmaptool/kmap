import XCTest

@testable import kmap

final class TypCursorTests: XCTestCase {
    func testNumbersAreLittleEndianAndZeroPastTheEnd() {
        var cursor = TypCursor([1, 2, 3, 4, 5, 6, 7], at: 0)
        XCTAssertEqual(cursor.u1(), 1)
        XCTAssertEqual(cursor.u2(), 0x0302)
        XCTAssertEqual(cursor.un(3), 0x060504)
        XCTAssertEqual(cursor.u4(), 7)
        XCTAssertEqual(cursor.position, 10)
    }

    func testBytesPastTheEndAreAnError() {
        var cursor = TypCursor([1, 2, 3], at: 1)
        XCTAssertThrowsError(try cursor.raw(3))
        XCTAssertThrowsError(try cursor.raw(-1))
        XCTAssertThrowsError(try cursor.rgb())
        XCTAssertEqual(cursor.position, 1)
        XCTAssertEqual(try cursor.raw(2), [2, 3])
        XCTAssertThrowsError(try cursor.labels(codePage: 1252))
    }

    func testATransparentSlotHasNoBytes() throws {
        var cursor = TypCursor([0x30, 0x20, 0x10, 0x60, 0x50, 0x40], at: 0)
        XCTAssertEqual(try cursor.colours([false, true, false]), ["#102030", nil, "#405060"])
        XCTAssertEqual(cursor.position, 6)
    }

    func testPixelsAreRowsOfWholeBytesFromTheLowBit() throws {
        var cursor = TypCursor([0b1110_0100, 0b01, 0b0001_1011, 0b10], at: 0)
        XCTAssertEqual(try cursor.pixels(width: 5, height: 2, bitsPerPixel: 2), [[0, 1, 2, 3, 1], [3, 2, 1, 0, 2]])
        var pattern = TypCursor([1, 0, 0, 0x80], at: 0)
        XCTAssertEqual(try pattern.pattern(height: 1), [[0] + [Int](repeating: 1, count: 30) + [0]])
    }

    /// Its length is of 1 byte or 2.
    func testTheLabelsHaveTheirLengthBeforeThem() throws {
        let labels: [UInt8] = [0, 0x41, 0, 0x19, 0xC4, 0xEE, 0xEC, 0]
        for length: [UInt8] in [[8 << 1 | 1], [8 << 2, 0]] {
            var cursor = TypCursor(length + labels + [9], at: 0)
            let found = try cursor.labels(codePage: 1251)
            XCTAssertEqual(found.map(\.language), [0, 0x19])
            XCTAssertEqual(found.map(\.text), ["A", "\u{414}\u{43E}\u{43C}"])
            XCTAssertEqual(cursor.u1(), 9)
        }
        XCTAssertEqual(TypCursor.labels(in: [0, 0x41], codePage: 1252).map(\.text), ["A"], "without its 0")
        XCTAssertEqual(TypCursor.labels(in: [5], codePage: 1252).map(\.text), [""])
    }
}
