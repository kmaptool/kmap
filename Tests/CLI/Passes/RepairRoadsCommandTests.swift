import XCTest

@testable import kmap

final class RepairRoadsCommandTests: XCTestCase {
    /// The search grid grows with the square of the reach.
    func testALimitPastABuildsRangeIsRefused() {
        let missing = NSTemporaryDirectory() + "no-such-\(UUID().uuidString).osm.pbf"
        for limit in ["1e30", "51", "-1", "much"] {
            XCTAssertEqual(
                RepairRoadsCommand(arguments: [missing, missing + ".out", "--limit=\(limit)"]).run(),
                CLIExit.refused,
                limit
            )
        }
    }

    private func folders(_ pass: AnnotatePass) -> [URL]? {
        guard case .folders(let folders) = pass.repair.terrain else { return nil }
        return folders
    }

    func testEveryFlagReachesThePass() {
        let source = URL(fileURLWithPath: "/a.pbf"), out = URL(fileURLWithPath: "/b.pbf")
        let plain = RepairRoadsCommand.pass(CLIFlags([]), from: source, to: out)
        XCTAssertEqual(plain.repair.radius, BuildRecipe.defaultHealRadius)
        XCTAssertTrue(plain.repair.bridgesObstacles)
        XCTAssertFalse(plain.labels.dropsRepeatedDescriptions || plain.markDuplicateVenues)
        XCTAssertEqual(folders(plain), [CopernicusDEM.glo30.cacheDirectory])
        let flags = [
            "--limit=3", "--no-bridges", "--labels=ru", "--drop-duplicate-descriptions", "--mark-duplicate-venues",
            "--sources=view3,copernicus1"
        ]
        let asked = RepairRoadsCommand.pass(CLIFlags(flags), from: source, to: out)
        XCTAssertEqual(asked.repair.radius, 3)
        XCTAssertFalse(asked.repair.bridgesObstacles)
        XCTAssertEqual(asked.language, "ru")
        XCTAssertTrue(asked.labels.dropsRepeatedDescriptions && asked.markDuplicateVenues)
        XCTAssertEqual(folders(asked), DEMDirectories.ranked(chosen: ["view3", "copernicus1"]))
        XCTAssertNotEqual(folders(asked), folders(plain))
    }

    func testALanguageTheLinksAreNotNamedInIsRefused() {
        var code: Int32 = 0
        let written = CLICapture.of {
            code = RepairRoadsCommand(arguments: ["a.pbf", "b.pbf", "--labels=de"]).run()
        }
        XCTAssertEqual(code, CLIExit.refused)
        XCTAssertEqual(written.error, "--labels=de is not one of ru, en\n")
    }
}
