import XCTest

@testable import kmap

final class TIFFPackBitsTests: XCTestCase {
    /// The example of the TIFF specification.
    func testLiteralsAndRunsAreUnpacked() {
        let packed: [UInt8] = [
            0xFE, 0xAA, 0x02, 0x80, 0x00, 0x2A, 0xFD, 0xAA, 0x03, 0x80, 0x00, 0x2A, 0x22, 0xF7, 0xAA
        ]
        let plain: [UInt8] =
            [0xAA, 0xAA, 0xAA, 0x80, 0x00, 0x2A, 0xAA, 0xAA, 0xAA, 0xAA, 0x80, 0x00, 0x2A, 0x22]
            + [UInt8](repeating: 0xAA, count: 10)
        XCTAssertEqual(TIFFPackBits.decode(Data(packed), expecting: plain.count), plain)
        XCTAssertEqual(TIFFPackBits.decode(Data([0x80] + packed), expecting: plain.count), plain, "128 does nothing")
        XCTAssertEqual(TIFFPackBits.decode(Data(packed.dropLast()), expecting: plain.count), Array(plain.dropLast(10)))
    }
}
