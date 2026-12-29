import XCTest

@testable import kmap

final class ImgHeadTests: XCTestCase {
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

    func testTheDateOfTheMapIsRead() throws {
        let url = try container([("MAKEGMAP", "TYP", typBody(family: 1, product: 1))])
        XCTAssertNil(ImgHead.made(url), "0 is no month")
        var bytes = [UInt8](try Data(contentsOf: url))
        bytes.replaceSubrange(0x39..<0x40, with: [0xE8, 0x07, 12, 8, 13, 5, 7])
        try FileTools.write(Data(bytes), to: url)
        XCTAssertEqual(ImgHead.made(url), 1_733_663_107)
        bytes[0x3C] = 32
        try FileTools.write(Data(bytes), to: url)
        XCTAssertNil(ImgHead.made(url))
        try FileTools.write(Data(bytes.prefix(0x3F)), to: url)
        XCTAssertNil(ImgHead.made(url), "cut short")
        XCTAssertNil(ImgHead.made(directory.appendingPathComponent("nothing.img")))
    }
}
