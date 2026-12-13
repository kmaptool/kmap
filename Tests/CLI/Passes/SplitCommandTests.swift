import XCTest

@testable import kmap

final class SplitCommandTests: XCTestCase {
    /// Before the extract is read or the folder is made.
    func testAreasTheSplitterCannotCutByAreRefused() throws {
        let folder = try scratchFolder()
        let list = folder.appendingPathComponent("areas.list"), out = folder.appendingPathComponent("out")
        for areas in [
            "1: 0,0 to 4096,4100\n2: 0,4100 to 4096,4200\n3: 0,4200 to 4096,8192", "1: 0,0 to 0,2048",
            "1: 2147479552,0 to 2147481600,2048"
        ] {
            try areas.write(to: list, atomically: true, encoding: .utf8)
            XCTAssertEqual(
                SplitCommand(arguments: ["absent.osm.pbf", "--output-dir", out.path, "--use-areas", list.path]).run(),
                CLIExit.refused,
                areas
            )
        }
        XCTAssertFalse(FileManager.default.fileExists(atPath: out.path))
    }

    func testTheNumberAndTheSizeOfTheTilesAreThoseAsked() throws {
        let folder = try scratchFolder(), extract = folder.appendingPathComponent("a.osm.pbf")
        let writer = try PBFWriter(to: extract)
        writer.header(bbox: (minLat: 44, minLon: 34, maxLat: 46, maxLon: 36))
        let nodes = (0..<4000).map { index -> PBFWriter.Node in
            let lat = 44.1 + Double(index / 80) * 0.035, lon = 34.1 + Double(index % 80) * 0.022
            return PBFWriter.Node(id: Int64(index + 1), lat: lat, lon: lon, tags: [])
        }
        writer.nodes(nodes)
        try writer.finish()
        func tiles(_ flags: String...) throws -> [String] {
            let out = folder.appendingPathComponent(UUID().uuidString)
            var code: Int32 = 0
            let written = CLICapture.of {
                code = SplitCommand(arguments: [extract.path, "--output-dir", out.path] + flags).run()
            }
            XCTAssertEqual(code, 0, written.error)
            return FileTools.contents(of: out, extension: "pbf").map(\.lastPathComponent).sorted()
        }
        XCTAssertEqual(try tiles(), ["63410001.osm.pbf"])
        let cut = try tiles("--mapid=70000001", "--max-nodes=1500")
        XCTAssertGreaterThan(cut.count, 2)
        XCTAssertEqual(cut.first, "70000001.osm.pbf")
    }

    /// Skipped, its ground would be a hole in the map.
    func testAnAreaThatCannotBeReadStopsTheSplit() throws {
        let folder = try scratchFolder(), list = folder.appendingPathComponent("areas.list")
        try "1: 0,0 to 2048,2048\n2: 0,2O48 to 2048,4096\n".write(to: list, atomically: true, encoding: .utf8)
        var code: Int32 = 0
        let written = CLICapture.of {
            code = SplitCommand(arguments: ["a.pbf", "--output-dir", folder.path, "--use-areas", list.path]).run()
        }
        XCTAssertEqual(code, CLIExit.failed)
        XCTAssertEqual(written.error, "\(list.path): line 2 is not an area: 2: 0,2O48 to 2048,4096\n")
    }
}
