import XCTest

@testable import kmap

final class TypinfoCommandTests: XCTestCase {
    func testTypinfoOnSomethingThatIsNotAMapExitsNonZero() throws {
        let scratch = FileManager.default.temporaryDirectory
            .appendingPathComponent("not-a-map-\(UUID().uuidString).txt")
        try FileTools.write("just text", to: scratch)
        defer { try? FileManager.default.removeItem(at: scratch) }
        var code: Int32 = 0
        _ = CLICapture.of { code = TypinfoCommand(arguments: [scratch.path]).run() }
        XCTAssertEqual(code, 1)
        _ = CLICapture.of { code = TypinfoCommand(arguments: ["/nonexistent-\(UUID().uuidString).img"]).run() }
        XCTAssertEqual(code, 1)
    }

    func testWhatIsKnownOfTheStyleIsSaid() throws {
        let folder = try scratchFolder()
        func said(_ files: [(String, String, [UInt8])]) throws -> String? {
            let map = try ImgFixture.container(files, into: folder)
            return CLICapture.of { _ = TypinfoCommand(arguments: [map.path]).run() }.out
                .split(separator: "\n").last.map(String.init)
        }
        XCTAssertEqual(try said([("1", "TRE", [0])]), "  no TYP inside")
        XCTAssertEqual(
            try said([("M", "TYP", [UInt8](repeating: 0x41, count: 0x80))]),
            "  TYP present but its header could not be read"
        )
        XCTAssertEqual(
            try said([("M", "TYP", ImgFixture.typBody(family: 0, product: 1, extra: 9))]),
            "  TYP present but without a family id"
        )
        XCTAssertTrue(
            try said([("M", "TYP", ImgFixture.typBody(family: 7, product: 1, extra: 9))])?
                .hasPrefix("  TYP: family 7, product 1, ") == true
        )
    }
}
