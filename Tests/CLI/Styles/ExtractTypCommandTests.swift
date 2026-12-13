import XCTest

@testable import kmap

final class ExtractTypCommandTests: XCTestCase {
    private var written: Set<URL> = []

    func testAFileIsOverwrittenOnlyByForce() throws {
        let folder = try scratchFolder(), command = ExtractTypCommand(arguments: [])
        let map = try ImgFixture.container(
            [("MAPSTYLE", "TYP", ImgFixture.typBody(family: 6324, product: 1, extra: 2000))],
            into: folder
        )
        let name = map.deletingPathExtension().lastPathComponent.lowercased()
        let typ = folder.appendingPathComponent("\(name)-6324.typ")
        _ = CLICapture.of { XCTAssertNil(command.extract(map, into: folder, force: false, written: &written)) }
        let extracted = try Data(contentsOf: typ)
        XCTAssertGreaterThan(extracted.count, 2000)
        XCTAssertEqual(
            command.extract(map, into: folder, force: true, written: &written),
            "\(name)-6324.typ is already written from another map of this run"
        )
        written = []
        try FileTools.write("edited", to: typ)
        let kept = CLICapture.of { XCTAssertNil(command.extract(map, into: folder, force: false, written: &written)) }
        XCTAssertTrue(kept.out.contains("already exists — pass --force to overwrite"), kept.out)
        XCTAssertEqual(try String(contentsOf: typ, encoding: .utf8), "edited")
        _ = CLICapture.of { XCTAssertNil(command.extract(map, into: folder, force: true, written: &written)) }
        XCTAssertEqual(try Data(contentsOf: typ), extracted)
    }

    func testWhatHasNoTypIsSaid() throws {
        let folder = try scratchFolder(), text = folder.appendingPathComponent("a.txt")
        try FileTools.write("text", to: text)
        let command = ExtractTypCommand(arguments: [])
        XCTAssertEqual(command.extract(text, into: folder, force: false, written: &written), "not a Garmin IMG")
        let bare = try ImgFixture.container([("63240001", "TRE", [0])], into: folder)
        XCTAssertEqual(command.extract(bare, into: folder, force: false, written: &written), "no TYP inside")
        let nameless = try ImgFixture.container(
            [("M", "TYP", ImgFixture.typBody(family: 0, product: 1, extra: 2000))],
            into: folder
        )
        XCTAssertEqual(
            command.extract(nameless, into: folder, force: false, written: &written),
            "the TYP inside has no family id"
        )
        let damaged = try ImgFixture.container([("M", "TYP", [UInt8](repeating: 0x41, count: 0x80))], into: folder)
        XCTAssertEqual(
            command.extract(damaged, into: folder, force: false, written: &written),
            "the TYP inside could not be read"
        )
    }
}
