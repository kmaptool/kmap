import XCTest

@testable import kmap

final class TypPointImageReaderTests: XCTestCase {
    /// Packs values low bit first into 1 run, as mkgmap's BitWriter does.
    private func packed(_ fields: [(value: Int, bits: Int)]) -> [UInt8] {
        var out: [UInt8] = []
        var at = 0
        for field in fields {
            for bit in 0..<field.bits {
                if at % 8 == 0 { out.append(0) }
                if (field.value >> bit) & 1 == 1 { out[out.count - 1] |= UInt8(1 << (at % 8)) }
                at += 1
            }
        }
        return out
    }

    func testTheBitsPerPixelLadder() {
        XCTAssertEqual(TypPointImageReader.bitsPerPixel(forColours: 1), 1)
        XCTAssertEqual(TypPointImageReader.bitsPerPixel(forColours: 2), 2)
        XCTAssertEqual(TypPointImageReader.bitsPerPixel(forColours: 3), 2)
        XCTAssertEqual(TypPointImageReader.bitsPerPixel(forColours: 4), 4)
        XCTAssertEqual(TypPointImageReader.bitsPerPixel(forColours: 15), 4)
        XCTAssertEqual(TypPointImageReader.bitsPerPixel(forColours: 16), 8)
        XCTAssertEqual(TypPointImageReader.bitsPerPixel(forColours: 256), 8)
    }

    /// Mode 0x10 has its clear colour first, then 24 bits a pixel. The next element begins at the
    /// end of the image.
    func testATrueColourIconWithAClearColourIsReadToItsEnd() throws {
        let bytes: [UInt8] = [0, 0x10, 1, 2, 3] + [1, 2, 3, 0x30, 0x20, 0x10] + [0xAB]
        var cursor = TypCursor(bytes, at: 0)
        let image = try TypPointImageReader(width: 2, height: 1).read(from: &cursor)
        XCTAssertEqual(image.palette, [nil, "#102030"])
        XCTAssertEqual(image.pixels, [[0, 1]])
        XCTAssertEqual(cursor.u1(), 0xAB)
    }

    /// Mode 0x20 adds 4 bits of transparency to each pixel, without padding.
    func testATrueColourIconWithTransparencyIsReadAt28BitsAPixel() throws {
        let pixels = packed([(0, 8), (0, 8), (0xFF, 8), (0, 4), (9, 8), (9, 8), (9, 8), (15, 4)])
        XCTAssertEqual(pixels.count, 7)
        var cursor = TypCursor([0, 0x20] + pixels + [0xAB], at: 0)
        let image = try TypPointImageReader(width: 2, height: 1).read(from: &cursor)
        XCTAssertEqual(image.palette, ["#FF0000", nil])
        XCTAssertEqual(image.pixels, [[0, 1]])
        XCTAssertEqual(cursor.u1(), 0xAB)
    }

    func testAPlainTrueColourIconSharesASlotPerColour() throws {
        let bytes: [UInt8] = [0, 0] + [0x30, 0x20, 0x10, 0, 0, 0, 0x30, 0x20, 0x10] + [0xAB]
        var cursor = TypCursor(bytes, at: 0)
        let image = try TypPointImageReader(width: 3, height: 1).read(from: &cursor)
        XCTAssertEqual(image.palette, ["#102030", "#000000"])
        XCTAssertEqual(image.pixels, [[0, 1, 0]])
        XCTAssertEqual(cursor.u1(), 0xAB)
    }

    /// More colours than a palette holds: read to the end and left without a palette.
    func testATrueColourIconOfMoreColoursThanAPaletteIsReadPastAndLeftOut() throws {
        let colours: [UInt8] = (0..<300).flatMap { (n: Int) -> [UInt8] in [UInt8(n & 0xFF), UInt8(n >> 8), 7] }
        var cursor = TypCursor([0, 0] + colours + [0xAB], at: 0)
        let image = try TypPointImageReader(width: 20, height: 15).read(from: &cursor)
        XCTAssertTrue(image.palette.isEmpty)
        XCTAssertEqual(cursor.u1(), 0xAB)
    }

    /// 256 solid colours count as 0, the mark of true colour, so such an icon is left out.
    func testATrueColourIconOf256SolidColoursIsLeftOut() throws {
        let colours: [UInt8] = (0..<256).flatMap { (n: Int) -> [UInt8] in [UInt8(n), 0, 7] }
        var cursor = TypCursor([0, 0] + colours + [0xAB], at: 0)
        let image = try TypPointImageReader(width: 16, height: 16).read(from: &cursor)
        XCTAssertTrue(image.palette.isEmpty)
        XCTAssertEqual(cursor.u1(), 0xAB)
    }

    /// mkgmap writes the 4 bits of a mode-0x20 colour as transparency: 0 is opaque.
    func testAColourOfMode0x20IsOpaqueAtNoTransparency() throws {
        // 2 colours of 28 bits, low bit first: #332211 opaque, then black wholly clear.
        var bits: [Int] = []
        func put(_ value: Int, _ width: Int) { for bit in 0..<width { bits.append((value >> bit) & 1) } }
        put(0x11, 8); put(0x22, 8); put(0x33, 8); put(0, 4)
        put(0, 8); put(0, 8); put(0, 8); put(0xF, 4)
        var packed = [UInt8](repeating: 0, count: (bits.count + 7) / 8)
        for (at, bit) in bits.enumerated() where bit == 1 { packed[at / 8] |= UInt8(1 << (at % 8)) }
        var cursor = TypCursor([2, 0x20] + packed + [0, 0, 0, 0], at: 0)
        let image = try TypPointImageReader(width: 1, height: 1).read(from: &cursor)
        XCTAssertEqual(image.palette, ["#332211", nil])
    }
}
