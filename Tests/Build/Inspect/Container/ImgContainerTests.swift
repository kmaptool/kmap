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
        XCTAssertNil(ImgTyp.file(in: absent))
        XCTAssertNil(ImgTyp.identity(in: absent))
    }

    func testAFileTooShortToHoldAHeaderIsRefused() throws {
        let stub = directory.appendingPathComponent("short.img")
        try FileTools.write(Data([UInt8](repeating: 0, count: 64)), to: stub)
        XCTAssertFalse(ImgContainer.isImg(stub))
        XCTAssertTrue(ImgContainer.directory(of: stub).isEmpty)
    }

    func testASubfileIsReadBackThroughItsBlockList() throws {
        // The blocks of a subfile may be apart.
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
        // Nothing past the end, not the next subfile.
        XCTAssertNil(ImgContainer.read(sub, from: url, offset: 1500, length: 10))
    }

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
        // The headers of a locked map are not readable, but it is whole.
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

    func testABrokenContainerIsReadOrRefusedButNeverFatal() throws {
        var noise = SplitMix64(state: 0xBADF00D)
        let folder = try scratchFolder()

        for round in 0..<60 {
            // Long enough for the header and the block list.
            var bytes = [UInt8](repeating: 0, count: 0x2000)
            for (i, b) in Array("DSKIMG".utf8).enumerated() { bytes[0x10 + i] = b }
            for _ in 0..<(round + 1) * 8 {
                let at = Int.random(in: 0..<bytes.count, using: &noise)
                bytes[at] = UInt8.random(in: 0...255, using: &noise)
            }
            let url = folder.appendingPathComponent("round-\(round).img")
            try FileTools.write(Data(bytes), to: url)

            let files = ImgContainer.directory(of: url)
            // No read goes past the end of the file.
            for file in files.prefix(4) {
                let data = ImgContainer.read(file, from: url)
                XCTAssertLessThanOrEqual(
                    data?.count ?? 0,
                    bytes.count,
                    "a subfile cannot be bigger than the file holding it"
                )
            }
            _ = ImgTyp.identity(in: url)
        }
    }

    func testASubFileClaimingFourGigabytesDoesNotAskForFourGigabytes() throws {
        // The size is a 32-bit field of a foreign file, and must not be allocated unchecked.
        let folder = try scratchFolder()

        let url = folder.appendingPathComponent("small.img")
        try FileTools.write(Data([UInt8](repeating: 0, count: 0x1000)), to: url)

        let liar = ImgSubFile(
            name: "LIAR",
            ext: "TYP",
            size: Int(UInt32.max),
            blocks: [1, 2],
            blockSize: 512
        )
        let data = ImgContainer.read(liar, from: url)
        XCTAssertLessThanOrEqual(data?.count ?? 0, 0x1000)
    }
}
