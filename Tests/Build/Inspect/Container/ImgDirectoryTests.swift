import XCTest

@testable import kmap

final class ImgDirectoryTests: XCTestCase {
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

    /// Its end may be damaged, and a walk to it would read the whole file.
    func testADirectoryIsNotReadPastItsMostBytes() throws {
        let block = 1 << 20, most = 64 << 20
        for (offset, isFound) in [(most - 512, true), (most, false)] {
            var head = [UInt8](repeating: 0, count: 1024)
            head.replaceSubrange(0x10..<0x16, with: Array("DSKIMG".utf8))
            (head[0x40], head[0x61], head[0x62]) = (2, 9, 11)
            head += ImgFixture.entry(name: "", ext: "", size: 0, blocks: [70])
            let url = directory.appendingPathComponent("far.img")
            FileTools.removeIfPresent(url)
            try FileTools.write(Data(head), to: url)
            let handle = try FileHandle(forWritingTo: url)
            try handle.truncate(atOffset: UInt64(71 * block))
            // After the entry of the directory itself.
            try handle.seek(toOffset: UInt64(1024 + 512 + offset))
            try handle.write(contentsOf: ImgFixture.entry(name: "63240001", ext: "TRE", size: 1, blocks: [1]))
            try handle.close()
            XCTAssertEqual(ImgContainer.directory(of: url).count, isFound ? 1 : 0, "\(offset)")
        }
    }
}
