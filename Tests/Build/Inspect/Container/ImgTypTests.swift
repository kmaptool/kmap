import XCTest

@testable import kmap

final class ImgTypTests: XCTestCase {
    private var directory = URL(fileURLWithPath: "/tmp")

    override func setUpWithError() throws {
        directory = URL(fileURLWithPath: NSTemporaryDirectory())
            .appendingPathComponent("kmap-img-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
    }

    override func tearDownWithError() throws {
        try? FileManager.default.removeItem(at: directory)
    }

    private func container(
        _ files: [(name: String, ext: String, body: [UInt8])],
        signature: Bool = true
    ) throws -> URL {
        try ImgFixture.container(files, into: directory, signature: signature)
    }

    private func typBody(family: Int, product: Int, extra: Int = 0) -> [UInt8] {
        ImgFixture.typBody(family: family, product: product, extra: extra)
    }

    func testTheEmbeddedStyleIsFoundAndIdentifiedWithoutExtractingIt() throws {
        let url = try container([
            ("63240001", "TRE", [UInt8](repeating: 0, count: 100)),
            ("MAPSTYLE", "TYP", typBody(family: 6324, product: 2, extra: 4000))
        ])
        XCTAssertEqual(ImgTyp.file(in: url)?.fullName, "MAPSTYLE.TYP")
        let identity = try XCTUnwrap(ImgTyp.identity(in: url))
        XCTAssertEqual(identity.familyID, 6324)
        XCTAssertEqual(identity.productID, 2)
        XCTAssertEqual(identity.size, 0x40 + 4000)
    }

    func testAMapWithNoStyleInsideSaysSoRatherThanGuessing() throws {
        let url = try container([("63240001", "TRE", [UInt8](repeating: 0, count: 100))])
        XCTAssertNil(ImgTyp.file(in: url))
        XCTAssertNil(ImgTyp.identity(in: url))
        XCTAssertThrowsError(
            try ImgTyp.extract(
                from: url,
                to: directory.appendingPathComponent("a.typ")
            )
        )
    }

    func testSomethingCalledTYPThatIsNotOneIsNotIdentified() throws {
        // No `GARMIN TYP` mark inside.
        let url = try container([("MAKEGMAP", "TYP", [UInt8](repeating: 0x41, count: 0x40))])
        XCTAssertNotNil(ImgTyp.file(in: url))
        XCTAssertNil(ImgTyp.identity(in: url))
    }

    func testAStyleWithNoFamilyIsNotIdentifiedEither() throws {
        // Family 0 is none.
        let url = try container([("MAKEGMAP", "TYP", typBody(family: 0, product: 1))])
        XCTAssertNil(ImgTyp.identity(in: url))
    }

    func testTheEmbeddedStyleIsReadInPlaceAsExtractingWouldReadIt() throws {
        // Over 2 blocks, so the read follows the block list.
        var body = [UInt8](repeating: 0, count: 0x600)
        body[0] = 0x5B
        for (i, byte) in Array("GARMIN TYP".utf8).enumerated() { body[2 + i] = byte }
        body[0x2F] = 0x2A
        body[0x31] = 0x01
        let url = try container([("MAPSTYLE", "TYP", body)])
        let typ = try XCTUnwrap(ImgTyp.decoded(in: url))
        let out = directory.appendingPathComponent("style.typ")
        XCTAssertNoThrow(try ImgTyp.extract(from: url, to: out))
        let extracted = try TypBinaryReader.read(out)
        XCTAssertEqual(typ.familyID, 0x2A)
        XCTAssertEqual(typ.familyID, extracted.familyID)
        XCTAssertEqual(typ.productID, extracted.productID)
        XCTAssertEqual(typ.all.count, extracted.all.count)
    }

    func testNoStyleOrOneThatDoesNotDecodeReadsAsNone() throws {
        XCTAssertNil(try? ImgTyp.decoded(in: container([("63240001", "TRE", [UInt8](repeating: 0, count: 100))])))
        XCTAssertNil(try? ImgTyp.decoded(in: container([("MAKEGMAP", "TYP", [UInt8](repeating: 0x41, count: 0x80))])))
    }

    func testAnUnreadableStyleIsToldFromNone() throws {
        XCTAssertNil(
            try ImgTyp.decoded(in: container([("63240001", "TRE", [UInt8](repeating: 0, count: 100))]))
        )
        let damaged = try container([("MAKEGMAP", "TYP", [UInt8](repeating: 0x41, count: 0x80))])
        XCTAssertThrowsError(try ImgTyp.decoded(in: damaged)) {
            XCTAssertEqual(ErrorWords.of($0), t("not a TYP file — the GARMIN TYP signature is missing"))
        }
        let nameless = try container([("MAPSTYLE", "TYP", typBody(family: 0, product: 1, extra: 2000))])
        XCTAssertEqual(try ImgTyp.decoded(in: nameless)?.familyID, 0)
    }

    func testExtractingWritesTheStyleOutWholeAndCreatesTheFolderForIt() throws {
        let body = typBody(family: 6324, product: 1, extra: 2000)
        let url = try container([("MAPSTYLE", "TYP", body)])
        let out = directory.appendingPathComponent("styles/borrowed/style.typ")
        XCTAssertNoThrow(try ImgTyp.extract(from: url, to: out))
        XCTAssertEqual([UInt8](try Data(contentsOf: out)), body)
    }
}
