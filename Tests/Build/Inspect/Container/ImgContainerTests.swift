import XCTest

@testable import kmap

final class ImgContainerTests: XCTestCase {
    private var directory = URL(fileURLWithPath: "/tmp")

    override func setUpWithError() throws {
        directory = URL(fileURLWithPath: NSTemporaryDirectory())
            .appendingPathComponent("kmap-img-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
    }

    override func tearDownWithError() throws {
        try? FileManager.default.removeItem(at: directory)
    }

    // MARK: Recognising one
    func testAContainerIsRecognisedByItsSignatureAndNothingElse() throws {
        let real = try container([("MAKEGMAP", "TYP", typBody(family: 6324, product: 1))])
        XCTAssertTrue(ImgContainer.isImg(real))

        let fake = try container(
            [("MAKEGMAP", "TYP", typBody(family: 1, product: 1))],
            signature: false
        )
        XCTAssertFalse(ImgContainer.isImg(fake))
        XCTAssertTrue(ImgContainer.directory(of: fake).isEmpty)
    }

    func testSomethingThatIsNotAFileAtAllIsRefusedQuietly() {
        let absent = directory.appendingPathComponent("nothing.img")
        XCTAssertFalse(ImgContainer.isImg(absent))
        XCTAssertTrue(ImgContainer.directory(of: absent).isEmpty)
        XCTAssertNil(ImgContainer.typSubFile(in: absent))
        XCTAssertNil(ImgContainer.typIdentity(in: absent))
    }

    func testAFileTooShortToHoldAHeaderIsRefused() throws {
        let stub = directory.appendingPathComponent("short.img")
        try FileTools.write(Data([UInt8](repeating: 0, count: 64)), to: stub)
        XCTAssertFalse(ImgContainer.isImg(stub))
        XCTAssertTrue(ImgContainer.directory(of: stub).isEmpty)
    }

    func testTheDateOfTheMapIsRead() throws {
        let url = try container([("MAKEGMAP", "TYP", typBody(family: 1, product: 1))])
        XCTAssertNil(ImgContainer.made(url), "0 is no month")
        var bytes = [UInt8](try Data(contentsOf: url))
        bytes.replaceSubrange(0x39..<0x40, with: [0xE8, 0x07, 12, 8, 13, 5, 7])
        try FileTools.write(Data(bytes), to: url)
        XCTAssertEqual(ImgContainer.made(url), 1_733_663_107)
        bytes[0x3C] = 32
        try FileTools.write(Data(bytes), to: url)
        XCTAssertNil(ImgContainer.made(url))
        try FileTools.write(Data(bytes.prefix(0x3F)), to: url)
        XCTAssertNil(ImgContainer.made(url), "cut short")
        XCTAssertNil(ImgContainer.made(directory.appendingPathComponent("nothing.img")))
    }

    // MARK: The directory
    func testEverySubfileIsListedWithItsNameAndSize() throws {
        let url = try container([
            ("63240001", "TRE", [UInt8](repeating: 7, count: 300)),
            ("63240001", "RGN", [UInt8](repeating: 8, count: 900)),
            ("MAKEGMAP", "TYP", typBody(family: 6324, product: 1))
        ])
        let listed = ImgContainer.directory(of: url)
        XCTAssertEqual(listed.map(\.fullName), ["63240001.TRE", "63240001.RGN", "MAKEGMAP.TYP"])
        XCTAssertEqual(listed[0].size, 300)
        XCTAssertEqual(listed[1].size, 900)
        XCTAssertEqual(listed[0].blockSize, 512)
    }

    func testASubfileIsReadBackThroughItsBlockList() throws {
        // A subfile's blocks need not be contiguous.
        let body = (0..<1500).map { UInt8($0 % 251) }
        let url = try container([
            ("63240001", "RGN", body),
            ("MAKEGMAP", "TYP", typBody(family: 1, product: 1))
        ])
        let sub = try XCTUnwrap(ImgContainer.directory(of: url).first)
        XCTAssertEqual(ImgContainer.read(sub, from: url).map { [UInt8]($0) }, body)
        // A window crossing a block boundary.
        XCTAssertEqual(
            ImgContainer.read(sub, from: url, offset: 500, length: 200)
                .map { [UInt8]($0) },
            Array(body[500..<700])
        )
        // Past the end reads nothing, not the next subfile.
        XCTAssertNil(ImgContainer.read(sub, from: url, offset: 1500, length: 10))
    }

    // MARK: Whether it is whole
    func testAContainerWithEveryBlockAndHeaderIsWhole() throws {
        let url = try container([
            ("63240001", "TRE", headed("TRE", count: 700)),
            ("63240001", "RGN", headed("RGN", count: 1300))
        ])
        XCTAssertTrue(ImgContainer.isWhole(url))
    }

    func testAContainerCutShortIsNotWhole() throws {
        // As after a full disk on the last write, which mkgmap does not report.
        let url = try container([
            ("63240001", "TRE", headed("TRE", count: 700)),
            ("63240001", "RGN", headed("RGN", count: 1300))
        ])
        let bytes = try Data(contentsOf: url)
        try FileTools.write(bytes.prefix(bytes.count - 600), to: url)
        XCTAssertFalse(ImgContainer.isWhole(url))
        XCTAssertFalse(ImgContainer.isWhole(url, headers: false))
    }

    func testASubfileWithNoHeaderIsNotWholeUnlessHeadersAreNotAskedFor() throws {
        let url = try container([
            ("63240001", "TRE", headed("TRE", count: 700)),
            ("63240001", "RGN", [UInt8](repeating: 0, count: 1300))
        ])
        XCTAssertFalse(ImgContainer.isWhole(url))
        // A locked map's headers are unreadable; it is whole all the same.
        XCTAssertTrue(ImgContainer.isWhole(url, headers: false))
    }

    /// mkgmap writes that entry last.
    func testADirectoryWithoutItsOwnEntryIsNotWhole() throws {
        let url = try container([("63240001", "TRE", headed("TRE", count: 700))])
        var bytes = [UInt8](try Data(contentsOf: url))
        bytes[2 * ImgFixture.blockSize] = 0
        try FileTools.write(Data(bytes), to: url)
        XCTAssertFalse(ImgContainer.isWhole(url))
        XCTAssertTrue(ImgContainer.isWhole(url, headers: false), "a map kmap did not build is read as it is")
    }

    func testAContainerWithAnEmptyDirectoryIsNotWhole() throws {
        let url = try container([])
        XCTAssertFalse(ImgContainer.isWhole(url))
    }

    // MARK: The TYP inside
    func testTheEmbeddedStyleIsFoundAndIdentifiedWithoutExtractingIt() throws {
        let url = try container([
            ("63240001", "TRE", [UInt8](repeating: 0, count: 100)),
            ("MAPSTYLE", "TYP", typBody(family: 6324, product: 2, extra: 4000))
        ])
        XCTAssertEqual(ImgContainer.typSubFile(in: url)?.fullName, "MAPSTYLE.TYP")
        let identity = try XCTUnwrap(ImgContainer.typIdentity(in: url))
        XCTAssertEqual(identity.familyID, 6324)
        XCTAssertEqual(identity.productID, 2)
        XCTAssertEqual(identity.size, 0x40 + 4000)
    }

    func testAMapWithNoStyleInsideSaysSoRatherThanGuessing() throws {
        let url = try container([("63240001", "TRE", [UInt8](repeating: 0, count: 100))])
        XCTAssertNil(ImgContainer.typSubFile(in: url))
        XCTAssertNil(ImgContainer.typIdentity(in: url))
        XCTAssertThrowsError(
            try ImgContainer.extractTYP(
                from: url,
                to: directory.appendingPathComponent("a.typ")
            )
        )
    }

    func testSomethingCalledTYPThatIsNotOneIsNotIdentified() throws {
        // No `GARMIN TYP` mark inside.
        let url = try container([("MAKEGMAP", "TYP", [UInt8](repeating: 0x41, count: 0x40))])
        XCTAssertNotNil(ImgContainer.typSubFile(in: url))
        XCTAssertNil(ImgContainer.typIdentity(in: url))
    }

    func testAStyleWithNoFamilyIsNotIdentifiedEither() throws {
        // Family 0 is none.
        let url = try container([("MAKEGMAP", "TYP", typBody(family: 0, product: 1))])
        XCTAssertNil(ImgContainer.typIdentity(in: url))
    }

    func testTheEmbeddedStyleIsReadInPlaceAsExtractingWouldReadIt() throws {
        // Over 2 blocks, so the read follows the block list.
        var body = [UInt8](repeating: 0, count: 0x600)
        body[0] = 0x5B
        for (i, byte) in Array("GARMIN TYP".utf8).enumerated() { body[2 + i] = byte }
        body[0x2F] = 0x2A
        body[0x31] = 0x01
        let url = try container([("MAPSTYLE", "TYP", body)])
        let typ = try XCTUnwrap(ImgContainer.typ(in: url))
        let out = directory.appendingPathComponent("style.typ")
        XCTAssertNoThrow(try ImgContainer.extractTYP(from: url, to: out))
        let extracted = try TypBinary.read(out)
        XCTAssertEqual(typ.familyID, 0x2A)
        XCTAssertEqual(typ.familyID, extracted.familyID)
        XCTAssertEqual(typ.productID, extracted.productID)
        XCTAssertEqual(typ.all.count, extracted.all.count)
    }

    func testNoStyleOrOneThatDoesNotDecodeReadsAsNone() throws {
        XCTAssertNil(ImgContainer.typ(in: try container([("63240001", "TRE", [UInt8](repeating: 0, count: 100))])))
        XCTAssertNil(ImgContainer.typ(in: try container([("MAKEGMAP", "TYP", [UInt8](repeating: 0x41, count: 0x80))])))
    }

    func testAnUnreadableStyleIsToldFromNone() throws {
        XCTAssertNil(
            try ImgContainer.decodedTyp(in: container([("63240001", "TRE", [UInt8](repeating: 0, count: 100))]))
        )
        let damaged = try container([("MAKEGMAP", "TYP", [UInt8](repeating: 0x41, count: 0x80))])
        XCTAssertThrowsError(try ImgContainer.decodedTyp(in: damaged)) {
            XCTAssertEqual(ErrorWords.of($0), t("not a TYP file — the GARMIN TYP signature is missing"))
        }
        let nameless = try container([("MAPSTYLE", "TYP", typBody(family: 0, product: 1, extra: 2000))])
        XCTAssertEqual(try ImgContainer.decodedTyp(in: nameless)?.familyID, 0)
    }

    func testExtractingWritesTheStyleOutWholeAndCreatesTheFolderForIt() throws {
        let body = typBody(family: 6324, product: 1, extra: 2000)
        let url = try container([("MAPSTYLE", "TYP", body)])
        let out = directory.appendingPathComponent("styles/borrowed/style.typ")
        XCTAssertNoThrow(try ImgContainer.extractTYP(from: url, to: out))
        XCTAssertEqual([UInt8](try Data(contentsOf: out)), body)
    }

    // MARK: A container built by hand
    private func entry(name: String, ext: String, size: Int, blocks: [Int]) -> [UInt8] {
        ImgFixture.entry(name: name, ext: ext, size: size, blocks: blocks)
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

    private func headed(_ ext: String, count: Int) -> [UInt8] {
        var body = [UInt8](repeating: 0x5A, count: count)
        for (i, byte) in Array("GARMIN \(ext)".utf8).enumerated() { body[2 + i] = byte }
        return body
    }
}
