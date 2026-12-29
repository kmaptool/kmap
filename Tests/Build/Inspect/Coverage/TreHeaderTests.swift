import XCTest

@testable import kmap

final class TreHeaderTests: XCTestCase {
    /// In map units.
    private func treHeader(north: Int, east: Int, south: Int, west: Int) -> [UInt8] {
        var header = [UInt8](repeating: 0, count: 0x30)
        header[0] = 0x30
        for (at, byte) in Array("GARMIN TRE".utf8).enumerated() { header[2 + at] = byte }
        for (value, offset) in [(north, 0x15), (east, 0x18), (south, 0x1B), (west, 0x1E)] {
            let raw = value & 0xFF_FFFF
            header[offset] = UInt8(raw & 0xFF)
            header[offset + 1] = UInt8((raw >> 8) & 0xFF)
            header[offset + 2] = UInt8((raw >> 16) & 0xFF)
        }
        return header
    }

    func testASignedTwentyFourBitValueReadsBothWays() {
        XCTAssertEqual(TreHeader.signed24([0x01, 0x00, 0x00], at: 0), 1)
        // 0x800000 is the sign bit.
        XCTAssertEqual(TreHeader.signed24([0x00, 0x00, 0x80], at: 0), -(1 << 23))
        XCTAssertEqual(TreHeader.signed24([0xFF, 0xFF, 0xFF], at: 0), -1)
        XCTAssertNil(TreHeader.signed24([0x01, 0x02], at: 0), "two bytes are not three")
    }

    /// The length, `GARMIN TRE`, and at 0x15 the north, east, south and west.
    func testTheBoundsComeOutOfATREHeader() {
        var header = [UInt8](repeating: 0, count: 0x30)
        header[0] = 0x30
        for (at, byte) in Array("GARMIN TRE".utf8).enumerated() { header[2 + at] = byte }
        func put(_ value: Int, at offset: Int) {
            let raw = value < 0 ? value + (1 << 24) : value
            header[offset] = UInt8(raw & 0xFF)
            header[offset + 1] = UInt8((raw >> 8) & 0xFF)
            header[offset + 2] = UInt8((raw >> 16) & 0xFF)
        }
        put(1 << 22, at: 0x15)  // north 90
        put(1 << 21, at: 0x18)  // east 45
        put(0, at: 0x1B)  // south 0
        put(-(1 << 21), at: 0x1E)  // west -45

        let box = TreHeader.box(header)
        XCTAssertNotNil(box)
        XCTAssertEqual(box!.maxLat, 90, accuracy: 1e-9)
        XCTAssertEqual(box!.maxLon, 45, accuracy: 1e-9)
        XCTAssertEqual(box!.minLat, 0, accuracy: 1e-9)
        XCTAssertEqual(box!.minLon, -45, accuracy: 1e-9)
    }

    /// mkgmap stores an east edge on 180 deg as -180.
    func testAnEastEdgeOn180IsNotReadAsMinus180() {
        let box = TreHeader.box(treHeader(north: -(1 << 19), east: 1 << 23, south: -(1 << 20), west: 8_294_400))
        XCTAssertEqual(box?.maxLon ?? 0, 180, accuracy: 1e-9)
        XCTAssertEqual(box?.minLon ?? 0, 177.978515625, accuracy: 1e-9)
    }

    /// Both edges of the whole circle have the same 24 bits.
    func testAnOverviewFromMinus180To180IsTheWholeCircle() {
        let box = TreHeader.box(treHeader(north: -(1 << 19), east: 1 << 23, south: -(1 << 20), west: -(1 << 23)))
        XCTAssertEqual(box?.minLon ?? 0, -180, accuracy: 1e-9)
        XCTAssertEqual(box?.maxLon ?? 0, 180, accuracy: 1e-9)
    }

    func testAnOverviewOverTheSeamRunsPast180() {
        let box = TreHeader.box(treHeader(north: -(1 << 19), east: -(1 << 22), south: -(1 << 20), west: 1 << 22))
        XCTAssertEqual(box?.minLon ?? 0, 90, accuracy: 1e-9)
        XCTAssertEqual(box?.maxLon ?? 0, 270, accuracy: 1e-9)
    }

    /// A west edge on -180 stays.
    func testAWestEdgeOnMinus180StaysThere() {
        let box = TreHeader.box(treHeader(north: -(1 << 19), east: -(1 << 22), south: -(1 << 20), west: -(1 << 23)))
        XCTAssertEqual(box?.minLon ?? 0, -180, accuracy: 1e-9)
        XCTAssertEqual(box?.maxLon ?? 0, -90, accuracy: 1e-9)
    }

    func testSomethingThatIsNotATREIsRefused() {
        var header = [UInt8](repeating: 0, count: 0x30)
        for (at, byte) in Array("GARMIN RGN".utf8).enumerated() { header[2 + at] = byte }
        XCTAssertNil(TreHeader.box(header))
        XCTAssertNil(TreHeader.box([0x10, 0x00]), "too short to say anything")
    }
}
