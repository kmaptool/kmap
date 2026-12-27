import XCTest

@testable import kmap

final class Tif2hgtCommandTests: XCTestCase {
    private var folder = URL(fileURLWithPath: "/")

    override func setUpWithError() throws { folder = try scratchFolder() }

    private func run(_ cell: String) -> Int32 {
        let out = folder.appendingPathComponent("out.hgt").path
        return Tif2hgtCommand(arguments: [cell, "--dir", folder.path, "--out", out]).run()
    }

    func testANameThatIsNoCellIsRefused() {
        for name in ["X1", "N4", "N91E001", "N01E181", "44E034", "NE", "N+42E+01"] {
            XCTAssertEqual(run(name), CLIExit.refused, name)
        }
    }

    /// Without it the east edge is empty.
    func testANeighbourThatIsRefusedIsNamed() throws {
        for (cell, name) in [(cell(-34, -71), "S34W071"), (cell(10, 10), "S34W070")] {
            let raster = try TIFFBuilder.wholeCell(cell, of: 0x43)
            try FileTools.write(raster, to: folder.appendingPathComponent(name + ".tif"))
        }
        let said = CLICapture.of { XCTAssertEqual(run("S34W071"), 0) }
        XCTAssertTrue(said.error.hasPrefix("S34W070: left out of the edge matching"), said.error)
    }

    func testTheTileIsWritten() throws {
        XCTAssertNotEqual(run("S34W071"), 0, "nothing covers it")
        try FileTools.write(
            TIFFBuilder.wholeCell(cell(-34, -71), of: 0x43),
            to: folder.appendingPathComponent("S34W071.tif")
        )
        XCTAssertEqual(run("S34W071"), 0)
        XCTAssertEqual(
            try Data(contentsOf: folder.appendingPathComponent("out.hgt")).count,
            HGTGrid.oneArcSecond.bytes
        )
    }
}
