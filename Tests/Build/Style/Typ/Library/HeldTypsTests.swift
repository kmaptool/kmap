import XCTest

@testable import kmap

final class HeldTypsTests: XCTestCase {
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

    private func library() -> URL { folder.appendingPathComponent("library", isDirectory: true) }

    func testWhatIsHeldIsAnsweredByTheBytesFirstAndTheFamilySecond() throws {
        let library = self.library()
        let taken = try makeTyp(named: "taken.typ", family: 1540, product: 1)
        try TypImport.take(at: taken, into: library)

        let held = HeldTyps(in: library)

        let same = TypCandidate(
            url: taken,
            isEmbedded: false,
            familyID: 1540,
            productID: 1,
            size: 0,
            name: "taken",
            location: "somewhere",
            fingerprint: TypFingerprint.of(taken)
        )
        guard case .exact(let name) = held.holding(of: same) else {
            return XCTFail("the file that was imported is not recognised as held")
        }
        XCTAssertTrue(name.contains("taken"))

        let sibling = try makeTyp(named: "sibling.typ", family: 1540, product: 1)
        var bytes = try Data(contentsOf: sibling)
        bytes[0x50] = 0x11
        try FileTools.write(bytes, to: sibling)
        let other = TypCandidate(
            url: sibling,
            isEmbedded: false,
            familyID: 1540,
            productID: 1,
            size: 0,
            name: "sibling",
            location: "somewhere",
            fingerprint: TypFingerprint.of(sibling)
        )
        XCTAssertEqual(held.holding(of: other), .family)

        let stranger = TypCandidate(
            url: taken,
            isEmbedded: false,
            familyID: 9999,
            productID: 1,
            size: 0,
            name: "stranger",
            location: "elsewhere",
            fingerprint: 12345
        )
        XCTAssertEqual(held.holding(of: stranger), .none)
    }

    func testACandidateNothingCouldBeReadFromFallsBackToItsFamily() throws {
        let library = self.library()
        let taken = try makeTyp(named: "taken.typ", family: 1560, product: 2)
        try TypImport.take(at: taken, into: library)

        let unreadable = TypCandidate(
            url: taken,
            isEmbedded: false,
            familyID: 1560,
            productID: 2,
            size: 0,
            name: "?",
            location: "?",
            fingerprint: 0
        )
        XCTAssertEqual(
            HeldTyps(in: library).holding(of: unreadable),
            .family,
            "a fingerprint of zero must not match anything exactly"
        )
    }

    func testAnOriginalWithoutItsStyleIsNotHeld() throws {
        let source = try makeTyp(named: "borrowed-1535.typ", family: 1535)
        let taken = try TypImport.take(at: source, into: library())
        XCTAssertEqual(HeldTyps(in: library()).exact.count, 1)
        try FileTools.remove(taken.url)
        XCTAssertEqual(HeldTyps(in: library()).exact.count, 0)
    }
}
