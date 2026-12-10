import XCTest

@testable import kmap

final class ImgBitReaderTests: XCTestCase {
    func testBitsComeFromTheLowEndOfEachByteFirst() {
        var bits = ImgBitReader([0b0000_0101], from: 0)
        XCTAssertEqual([bits.get1(), bits.get1(), bits.get1()], [true, false, true])
    }

    func testAFieldMayCrossAByteBoundary() {
        var bits = ImgBitReader([0xFF, 0x01], from: 0)
        XCTAssertEqual(bits.get(4), 0xF)
        XCTAssertEqual(bits.get(8), 0x1F)
        XCTAssertFalse(bits.overran)
    }

    func testASignedDeltaAndItsEscape() {
        // 4-bit fields, the first in the low nibble.
        var plain = ImgBitReader([0xD3], from: 0)
        XCTAssertEqual(plain.sget2(4), 3)
        XCTAssertEqual(plain.sget2(4), -3)
        // The most negative value adds the rest of the range and reads another.
        var up = ImgBitReader([0x28], from: 0)
        XCTAssertEqual(up.sget2(4), 9)
        var down = ImgBitReader([0xD8], from: 0)
        XCTAssertEqual(down.sget2(4), -10)
    }

    func testAReadPastTheStreamAnswersZeroAndSaysSo() {
        var bits = ImgBitReader([0xFF, 0xFF, 0xFF], from: 1, length: 1)
        XCTAssertEqual(bits.get(8), 0xFF)
        XCTAssertFalse(bits.overran)
        XCTAssertEqual(bits.get(8), 0)
        XCTAssertTrue(bits.overran)
    }
}
