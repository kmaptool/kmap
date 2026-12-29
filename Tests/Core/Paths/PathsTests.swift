import XCTest

@testable import kmap

final class PathsTests: XCTestCase {
    func testEverythingKmapOwnsSitsUnderOneRoot() {
        // A test run has a root of its own, see `TestRun.isOn`.
        let root = Paths.root.path
        XCTAssertFalse(root.isEmpty)
        for url in [
            Paths.settingsFile, Paths.cache, Paths.indexCache, Paths.pbfCache,
            Paths.hgtCache, Paths.tools,
            Paths.seaData, Paths.boundsData, Paths.styles, Paths.work, Paths.logs
        ] {
            XCTAssertTrue(url.path.hasPrefix(root + "/"), url.path)
        }
    }

    /// The root of a run that is not a test.
    func testTheRealRootIsTheDotDirectoryInTheHome() throws {
        #if os(Windows)
        throw XCTSkip("in the local application data here")
        #else
        XCTAssertEqual(Paths.defaultRoot().path, Paths.home.path + "/.kmap")
        #endif
    }

    func testWindowsPutsItInLocalAppDataRatherThanADotDirectory() {
        // Not Roaming, which is copied over the network at each login.
        let root = Paths.defaultRoot(
            .windows,
            environment: ["LOCALAPPDATA": #"C:\Users\k\AppData\Local"#]
        )
        // On a Mac a drive letter is a relative name, so only the end is compared.
        XCTAssertTrue(
            root.nativePath.hasSuffix(#"C:\Users\k\AppData\Local"# + "/kmap")
                || root.nativePath.hasSuffix(#"C:\Users\k\AppData\Local\kmap"#),
            root.nativePath
        )
    }

    func testWindowsWithoutTheVariableFallsBackToWhereItAlwaysIs() {
        // Not a folder named "" at the root of the drive.
        let root = Paths.defaultRoot(.windows, environment: [:])
        XCTAssertTrue(root.path.hasSuffix("/AppData/Local/kmap"), root.path)
        XCTAssertTrue(root.path.hasPrefix(Paths.home.path), root.path)
    }

    func testEveryUnixKeepsTheDotDirectoryItAlwaysHad() {
        // Also in WSL.
        for platform in [Platform.macOS, .linux, .wsl] {
            XCTAssertEqual(
                Paths.defaultRoot(
                    platform,
                    environment: ["LOCALAPPDATA": #"C:\x"#]
                ).path,
                Paths.home.path + "/.kmap",
                "\(platform)"
            )
        }
    }

    func testAnEmptyVariableIsTreatedAsAbsentRatherThanAsARootDirectory() {
        let root = Paths.defaultRoot(.windows, environment: ["LOCALAPPDATA": ""])
        XCTAssertTrue(root.path.hasSuffix("/AppData/Local/kmap"), root.path)
    }

    func testTheFinishedMapsGoOutsideItWhereAPersonCanFindThem() {
        XCTAssertFalse(Paths.defaultOutput.path.hasPrefix(Paths.root.path))
        // In the home folder and not hidden.
        XCTAssertEqual(Paths.defaultOutput(.macOS).path, Paths.home.path + "/kmap")
        XCTAssertEqual(Paths.defaultOutput(.linux).path, Paths.home.path + "/kmap")
    }

    func testOnWindowsTheyGoWhereWindowsPutsWhatAPersonMade() {
        let made = Paths.defaultOutput(.windows, environment: ["USERPROFILE": #"C:\Users\k"#])
        XCTAssertTrue(made.path.hasSuffix("/Documents/kmap"), made.path)
        XCTAssertTrue(made.path.contains("Users"), made.path)
    }

    func testAnEmptyProfileVariableFallsBackToTheHomeDirectory() {
        let made = Paths.defaultOutput(.windows, environment: ["USERPROFILE": ""])
        XCTAssertTrue(made.path.hasPrefix(Paths.home.path), made.path)
        XCTAssertTrue(made.path.hasSuffix("/Documents/kmap"), made.path)
    }

    func testTheCachesAreToldApartSoOneDoesNotClearTheOther() {
        // The 2 caches are cleared apart.
        XCTAssertNotEqual(Paths.pbfCache, Paths.hgtCache)
        XCTAssertEqual(Paths.pbfCache.lastPathComponent, "pbf")
        XCTAssertEqual(Paths.hgtCache.lastPathComponent, "hgt")
        XCTAssertEqual(Paths.indexCache.lastPathComponent, "geofabrik-index.json")
    }
}
