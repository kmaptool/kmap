import XCTest

@testable import kmap

final class BurnPeaksCommandTests: XCTestCase {
    /// It writes a copy: over the source the measured heights would be lost.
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

    func testEveryFlagReachesThePass() {
        let tiles = URL(fileURLWithPath: "/hgt"), out = URL(fileURLWithPath: "/out")
        let flags = CLIFlags(["--pbf=/a.pbf", "--pbf=/b.pbf", "--threshold=50", "--radius=500"])
        let burn = BurnPeaksCommand.pass(flags, over: tiles, into: out)
        XCTAssertEqual(burn.extracts.map(\.path), ["/a.pbf", "/b.pbf"])
        XCTAssertEqual([burn.hgt, burn.out], [tiles, out])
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
}
