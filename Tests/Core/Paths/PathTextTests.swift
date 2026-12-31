import XCTest

@testable import kmap

final class PathTextTests: XCTestCase {
    func testATildeIsExpandedSoAPersonCanTypePathsNaturally() {
        let home = Paths.home.path
        XCTAssertEqual(PathText.expand("~/Maps").path, home + "/Maps")
        XCTAssertEqual(PathText.expand("  ~/Maps  ").path, home + "/Maps")
        XCTAssertEqual(PathText.expand("~").path, home)
        // As copied from Windows Explorer.
        XCTAssertEqual(PathText.expand(" \"~/My Maps\" ").path, home + "/My Maps")
        XCTAssertEqual(PathText.expand("/Volumes/Card/Garmin").path, "/Volumes/Card/Garmin")
    }

    func testDisplayShortensTheHomeDirectoryAndLeavesTheRestAlone() {
        XCTAssertEqual(
            PathText.display(Paths.home.appendingPathComponent("Garmin/kmap")),
            "~/Garmin/kmap"
        )
        XCTAssertEqual(PathText.display(URL(fileURLWithPath: "/Volumes/Card")), "/Volumes/Card")
        XCTAssertEqual(PathText.display(Paths.home), "~")
        // The name of the folder only begins like the home folder.
        let sibling = Paths.home.path + "x/maps"
        XCTAssertEqual(PathText.display(URL(fileURLWithPath: sibling)), sibling)
    }

    func testExpandingAndDisplayingAreTheSameJourneyBackAndForth() {
        for path in ["~/Garmin/kmap", "~/Maps", "/Volumes/Card/Garmin"] {
            XCTAssertEqual(PathText.display(PathText.expand(path)), path)
        }
    }

    /// Relative to the current folder it would be another one at the next start.
    func testOnlyAFullPathNamesOneFolderWhereverKmapStarts() {
        XCTAssertTrue(PathText.isFull("~/maps"))
        XCTAssertTrue(PathText.isFull(" \"~/maps\" "))
        XCTAssertFalse(PathText.isFull("work"))
        XCTAssertTrue(PathText.isFull("~"))
        for user in ["~work", "~work/maps", "~root/maps"] { XCTAssertFalse(PathText.isFull(user), user) }
        #if os(Windows)
        XCTAssertTrue(PathText.isFull(#"~\maps"#))
        XCTAssertEqual(PathText.expand(#"~\maps"#).path, PathText.expand("~/maps").path)
        #endif
        XCTAssertFalse(PathText.isFull("./work"))
        #if os(Windows)
        XCTAssertTrue(PathText.isFull(#"D:\maps"#))
        XCTAssertTrue(PathText.isFull(#"\\server\share"#))
        XCTAssertFalse(PathText.isFull("D:maps"), "relative to the drive's own folder")
        #else
        XCTAssertTrue(PathText.isFull("/mnt/maps"))
        #endif
    }
}
