import XCTest

@testable import kmap

final class BurnPeaksCommandTests: XCTestCase {
    /// The command writes a copy: over the source the measured heights would be lost.
    func testTheTilesAreNotWrittenOverThemselves() throws {
        let folder = try scratchFolder().path
        for out in [folder, folder + "/", folder + "/../" + URL(fileURLWithPath: folder).lastPathComponent] {
            var code: Int32 = 0
            let written = CLICapture.of {
                code = BurnPeaksCommand(arguments: ["--pbf=a.pbf", "--hgt-dir", folder, "--out", out]).run()
            }
            XCTAssertEqual(code, CLIExit.refused, out)
            XCTAssertTrue(written.error.contains("the output folder is the input folder"), written.error)
        }
    }

    func testEveryFlagReachesThePass() throws {
        let tiles = try scratchFolder(), out = URL(fileURLWithPath: "/out")
        for name in ["n44e033.hgt", "notes.hgt", "N44E034.txt"] {
            try Data().write(to: tiles.appendingPathComponent(name))
        }
        let flags = CLIFlags(["--pbf=/a.pbf", "--pbf=/b.pbf", "--threshold=50", "--radius=500"])
        let burn = BurnPeaksCommand.pass(flags, over: tiles, into: out)
        XCTAssertEqual(burn.extracts.map(\.path), ["/a.pbf", "/b.pbf"])
        XCTAssertEqual(burn.tiles.keys.map(\.name).sorted(), ["N44E033"])
        XCTAssertEqual(burn.tiles[cell(44, 33)]?.source.lastPathComponent, "n44e033.hgt")
        XCTAssertEqual(burn.tiles[cell(44, 33)]?.copy.path, "/out/n44e033.hgt")
        XCTAssertEqual(burn.threshold, 50)
        XCTAssertEqual(burn.radius, 500)
    }

    func testAFolderOfTilesThatIsNotThereIsAFailure() throws {
        let folder = try scratchFolder().path
        var code: Int32 = 0
        let line = ["--pbf=a.pbf", "--hgt-dir", folder + "/no", "--out", folder + "/out"]
        let written = CLICapture.of { code = BurnPeaksCommand(arguments: line).run() }
        XCTAssertEqual(code, CLIExit.failed)
        XCTAssertEqual(written.error, "folder not found: \(folder)/no\n")
    }

    func testAFolderWithoutTilesIsAFailure() throws {
        let folder = try scratchFolder().path
        var code: Int32 = 0
        let line = ["--pbf=a.pbf", "--hgt-dir", folder, "--out", folder + "/out"]
        let written = CLICapture.of { code = BurnPeaksCommand(arguments: line).run() }
        XCTAssertEqual(code, CLIExit.failed)
        XCTAssertEqual(written.error, "no .hgt files in \(folder)\n")
        XCTAssertFalse(FileTools.exists(URL(fileURLWithPath: folder + "/out")))
    }

    func testATileThatDoesNotReadIsAFailure() throws {
        let folder = try scratchFolder(), tiles = folder.appendingPathComponent("hgt")
        Folders.ensure(tiles)
        try Data(count: 7).write(to: tiles.appendingPathComponent("N44E033.hgt"))
        let pbf = folder.appendingPathComponent("a.pbf"), writer = try PBFWriter(to: pbf)
        writer.header()
        writer.nodes([PBFNode(id: 1, lat: 44.5, lon: 33.5, tags: [("natural", "peak"), ("ele", "1040")])])
        try writer.finish()
        var code: Int32 = 0
        let line = ["--pbf", pbf.path, "--hgt-dir", tiles.path, "--out", folder.path + "/out"]
        let written = CLICapture.of { code = BurnPeaksCommand(arguments: line).run() }
        XCTAssertEqual(code, CLIExit.failed)
        XCTAssertTrue(written.error.hasPrefix("burn-peaks failed: N44E033.hgt"), written.error)
    }
}
