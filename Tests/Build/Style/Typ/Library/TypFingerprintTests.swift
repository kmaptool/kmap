import XCTest

@testable import kmap

final class TypFingerprintTests: XCTestCase {
    private var folder: URL!

    override func setUpWithError() throws {
        folder = URL(fileURLWithPath: NSTemporaryDirectory())
            .appendingPathComponent("typlib-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
    }

    override func tearDownWithError() throws {
        try? FileManager.default.removeItem(at: folder)
    }

    /// Only the header is real.
    private func makeTyp(named name: String, family: Int, product: Int = 1) throws -> URL {
        var bytes = [UInt8](repeating: 0, count: 0x60)
        bytes[0] = 0x5B  // header length, low byte
        for (i, b) in Array("GARMIN TYP".utf8).enumerated() { bytes[2 + i] = b }
        bytes[0x2F] = UInt8(family & 0xFF)
        bytes[0x30] = UInt8((family >> 8) & 0xFF)
        bytes[0x31] = UInt8(product & 0xFF)
        bytes[0x32] = UInt8((product >> 8) & 0xFF)
        let url = folder.appendingPathComponent(name)
        try FileTools.write(Data(bytes), to: url)
        return url
    }

    /// 1 product has several TYPs under 1 family.
    func testTwoTypsOfTheSameFamilyAreNotTheSameFile() throws {
        let one = try makeTyp(named: "style_1.typ", family: 1540)
        let two = try makeTyp(named: "style_2.typ", family: 1540)
        var bytes = try Data(contentsOf: two)
        bytes[0x50] = 0x7F
        try FileTools.write(bytes, to: two)

        XCTAssertNotEqual(
            TypFingerprint.of(one),
            TypFingerprint.of(two)
        )
    }

    func testTheSameBytesFingerprintTheSameWhateverTheyAreCalled() throws {
        let original = try makeTyp(named: "product.typ", family: 1550)
        let copy = folder.appendingPathComponent("renamed.typ")
        try FileManager.default.copyItem(at: original, to: copy)
        XCTAssertEqual(
            TypFingerprint.of(original),
            TypFingerprint.of(copy)
        )
        XCTAssertNotEqual(TypFingerprint.of(original), 0)
    }
}
