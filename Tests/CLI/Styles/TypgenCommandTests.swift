import XCTest

@testable import kmap

final class TypgenCommandTests: XCTestCase {
    private var folder = URL(fileURLWithPath: "/")
    private var palette = ""

    override func setUpWithError() throws {
        folder = try scratchFolder()
        let file = folder.appendingPathComponent("palette.txt")
        palette = file.path
        try FileTools.write("name Test\npoly 0x13 1 #d9d0c9  Building\nline 0x16 2 #fa8072  Path", to: file)
    }

    private func run(_ arguments: [String]) -> (code: Int32, out: String, error: String) {
        var code: Int32 = -1
        let written = CLICapture.of { code = TypgenCommand(arguments: arguments).run() }
        return (code, written.out, written.error)
    }

    func testTheSourceNamesItsFamily() {
        XCTAssertTrue(run([palette]).out.contains("FID=6325\n"), "the family of osm-carto")
        XCTAssertTrue(run([palette, "--fid=7001"]).out.contains("FID=7001\n"))
        for id in ["0", "65536", "x"] {
            let made = run([palette, "--fid=\(id)"])
            XCTAssertEqual(made.code, CLIExit.refused, id)
            XCTAssertEqual(made.error, "--fid must be a whole number from 1 to 65535\n", id)
        }
    }

    func testIconsAndPatternsAreReadFromBesideThePalette() throws {
        let icon = "[_point]\nType=0x2a\nSubType=0x00\nDayXpm=\"1 1 1 1\"\n\"1 c #123456\"\n\"1\"\n[end]"
        let pattern = "[_line]\nType=0x16\nXpm=\"0 0 1 0\"\n\"1 c #654321\"\n[end]"
        try FileTools.write(icon, to: folder.appendingPathComponent("points.txt"))
        try FileTools.write(pattern, to: folder.appendingPathComponent("graphics.txt"))
        let text = run([palette]).out
        XCTAssertTrue(text.contains("#123456"), text)
        XCTAssertTrue(text.contains("#654321"), text)
    }

    func testAFileHoldsWhatIsPrintedOtherwise() throws {
        let out = folder.appendingPathComponent("style.txt")
        let made = run([palette, "--out", out.path])
        XCTAssertEqual(made.code, 0, made.error)
        XCTAssertTrue(made.out.hasSuffix("  1 polygon(s), 1 line(s), FID 6325\n"), made.out)
        XCTAssertEqual(try String(contentsOf: out, encoding: .utf8) + "\n", run([palette]).out)
    }

    /// Skipped, the style would lose every icon.
    func testIconsThatCannotBeReadAreAFailure() throws {
        try FileTools.write(Data([0xFF, 0xFE, 0x00]), to: folder.appendingPathComponent("points.txt"))
        let made = run([palette])
        XCTAssertEqual(made.code, CLIExit.failed)
        XCTAssertTrue(made.error.contains("points.txt"), made.error)
    }
}
