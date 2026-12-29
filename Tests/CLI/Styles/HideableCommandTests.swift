import XCTest

@testable import kmap

final class HideableCommandTests: XCTestCase {
    private func run(_ arguments: [String]) async -> (code: Int32, out: String, error: String) {
        var code: Int32 = 0
        let written = await CLICapture.awaiting { code = await HideableCommand(arguments: arguments).run() }
        return (code, written.out, written.error)
    }

    func testAFilterMatchesTheIdAndTheNameInAnyCase() async {
        let made = await run(["CAFE"])
        XCTAssertEqual(made.code, 0)
        XCTAssertTrue(made.out.contains("amenity-cafe"), made.out)
        XCTAssertFalse(made.out.contains("barriers-fence"), made.out)
        let none = await run(["zzz"])
        XCTAssertEqual(none.code, CLIExit.failed)
        XCTAssertEqual(none.out, t("nothing found for \"%@\"", "zzz") + "\n")
    }

    func testQuietGoesWithRegenerating() async {
        let made = await run(["--quiet"])
        XCTAssertEqual(made.code, CLIExit.refused)
        XCTAssertEqual(made.error, "--quiet is used only with --regenerate\n")
    }

    func testTheCatalogueIsMadeFromAGivenPointsFile() async throws {
        let folder = try scratchFolder()
        let points = folder.appendingPathComponent("points"), out = folder.appendingPathComponent("out.txt")
        try "amenity=cafe [0x2a0e resolution 24]\n".write(to: points, atomically: true, encoding: .utf8)
        let printed = await run(["--points", points.path])
        XCTAssertEqual(printed.code, 0, printed.error)
        let written = await run(["--points", points.path, "--out", out.path])
        XCTAssertEqual(written.code, 0, written.error)
        XCTAssertEqual(try String(contentsOf: out, encoding: .utf8), printed.out)
        try FileTools.write("no rules", to: points)
        let empty = await run(["--points", points.path, "--out", out.path])
        XCTAssertEqual(empty.code, CLIExit.failed)
        XCTAssertEqual(empty.error, "no hideable features in \(PathText.display(points))\n")
        XCTAssertEqual(try String(contentsOf: out, encoding: .utf8), printed.out, "the earlier one is left")
        let missing = await run(["--points", folder.path + "/none"])
        XCTAssertEqual(missing.code, CLIExit.failed)
    }

    func testAFilterDoesNotGoWithRegenerating() async {
        let made = await run(["bench", "--regenerate"])
        XCTAssertEqual(made.code, CLIExit.refused)
        XCTAssertEqual(made.error, "unexpected argument for kmap hideable --regenerate: bench\n")
    }
}
