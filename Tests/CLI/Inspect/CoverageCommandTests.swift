import XCTest

@testable import kmap

final class CoverageCommandTests: XCTestCase {
    /// A TRE header with the box of a tile.
    private func tre(_ south: Double, _ west: Double, _ north: Double, _ east: Double) -> [UInt8] {
        var header = [UInt8](repeating: 0, count: 0x30)
        header[0] = 0x30
        for (at, byte) in Array("GARMIN TRE".utf8).enumerated() { header[2 + at] = byte }
        for (offset, degrees) in [(0x15, north), (0x18, east), (0x1B, south), (0x1E, west)] {
            let raw = Int(degrees * Double(1 << 24) / 360) & 0xFF_FFFF
            for byte in 0..<3 { header[offset + byte] = UInt8(raw >> (8 * byte) & 0xFF) }
        }
        return header
    }

    private func run(_ map: URL, _ rest: String...) -> (code: Int32, out: String, error: String) {
        var code: Int32 = 0
        let written = CLICapture.of { code = CoverageCommand(arguments: [map.path] + rest).run() }
        return (code, written.out, written.error)
    }

    func testAHoleBetweenTilesIsAFailure() throws {
        let whole = try ImgFixture.container(
            [("1", "TRE", tre(10, 10, 12, 11)), ("2", "TRE", tre(10, 11, 12, 12))],
            into: scratchFolder()
        )
        XCTAssertEqual(run(whole).code, 0)
        let holed = try ImgFixture.container(
            [("1", "TRE", tre(10, 10, 12, 11)), ("2", "TRE", tre(10, 11, 11, 12))],
            into: scratchFolder()
        )
        let made = run(holed, "--step=0.5")
        XCTAssertEqual(made.code, CLIExit.failed)
        XCTAssertTrue(made.out.contains("  hole 11.25 11.25\n"), made.out)
    }

    func testAMapCutShortIsNotMeasured() throws {
        let map = try ImgFixture.container([("1", "TRE", tre(10, 10, 12, 11))], into: scratchFolder())
        let bytes = try Data(contentsOf: map)
        try bytes.prefix(bytes.count - 512).write(to: map)
        let made = run(map)
        XCTAssertEqual(made.code, CLIExit.failed)
        XCTAssertTrue(made.error.contains("is cut short"), made.error)
    }

    /// The loop would not end.
    func testAStepTooSmallToMoveIsRefused() throws {
        let map = URL(fileURLWithPath: "/a.img")
        for step in ["0", "-1", "x"] {
            XCTAssertEqual(run(map, "--step=\(step)").error, "--step must be a positive number of degrees\n", step)
        }
        XCTAssertEqual(run(map, "--step=1e-300").error, "--step=1e-300 is below the precision of a coordinate\n")
        XCTAssertNotEqual(540 - MapCoverage.finestStep, 540)
    }

    func testAStepWiderThanTheMapStillSamplesIt() throws {
        let map = try ImgFixture.container([("1", "TRE", tre(10, 10, 12, 11))], into: scratchFolder())
        XCTAssertTrue(run(map, "--step=50").out.contains(t("%d of %d sample(s) fall in no tile", 0, 1)))
    }
}
