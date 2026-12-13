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

    func testEveryFlagReachesThePass() {
        let source = URL(fileURLWithPath: "/a.pbf"), out = URL(fileURLWithPath: "/b.pbf")
        let plain = RepairRoadsCommand.pass(CLIFlags([]), from: source, to: out)
        XCTAssertEqual(plain.repairRadius, BuildRecipe.defaultHealRadius)
        XCTAssertTrue(plain.bridgeObstacles)
        XCTAssertFalse(plain.dropDuplicateDescriptions || plain.markDuplicateVenues)
        XCTAssertEqual(plain.dem, [CopernicusDEM.glo30.cacheDirectory])
        let flags = [
            "--limit=3", "--no-bridges", "--labels=ru", "--drop-duplicate-descriptions", "--mark-duplicate-venues",
            "--sources=view3,copernicus1"
        ]
        let asked = RepairRoadsCommand.pass(CLIFlags(flags), from: source, to: out)
        XCTAssertEqual(asked.repairRadius, 3)
        XCTAssertFalse(asked.bridgeObstacles)
        XCTAssertEqual(asked.language, "ru")
        XCTAssertTrue(asked.dropDuplicateDescriptions && asked.markDuplicateVenues)
        XCTAssertEqual(asked.dem, DEMDirectories.ranked(chosen: ["view3", "copernicus1"]))
        XCTAssertNotEqual(asked.dem, plain.dem)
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
