import XCTest

@testable import kmap

final class CLISplitTests: XCTestCase {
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
                CLI.split(["absent.osm.pbf", "--output-dir", out.path, "--use-areas", list.path]),
                CLIOutput.Exit.refused,
                areas
            )
        }
        XCTAssertFalse(FileManager.default.fileExists(atPath: out.path))
    }
}
