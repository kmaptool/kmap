import XCTest

@testable import kmap

final class PathResolutionTests: XCTestCase {
    /// So that an output folder has 1 lock.
    func testAFolderResolvesAlikeBeforeAndAfterItIsMade() throws {
        let folder = try scratchFolder().appendingPathComponent("out/2026-10-05")
        let before = PathResolution.resolved(folder)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        XCTAssertEqual(before, PathResolution.resolved(folder))
    }

    func testTwoSpellingsOfAFolderAreOneWhereTheVolumeIgnoresCase() throws {
        let folder = try scratchFolder()
        let other = URL(fileURLWithPath: folder.path.uppercased())
        try XCTSkipUnless(FileTools.exists(other), "this volume tells the 2 apart")
        XCTAssertEqual(PathResolution.comparable(folder), PathResolution.comparable(other))
    }

    #if os(macOS)
    func testAVolumeThatTellsCaseApartKeepsBothSpellings() throws {
        let path = ProcessInfo.processInfo.environment["KMAP_CASE_SENSITIVE_VOLUME"]
        try XCTSkipIf(path == nil, "set KMAP_CASE_SENSITIVE_VOLUME to a folder on such a volume")
        let volume = URL(fileURLWithPath: path ?? "/")
        XCTAssertNotEqual(
            PathResolution.comparable(volume.appendingPathComponent("Maps")),
            PathResolution.comparable(volume.appendingPathComponent("maps"))
        )
    }
    #endif

    #if os(Linux)
    func testOnLinuxOnlyAWindowsDriveUnderWSLFoldsCase() {
        XCTAssertNotEqual(
            PathResolution.comparable(URL(fileURLWithPath: "/srv/Maps")),
            PathResolution.comparable(URL(fileURLWithPath: "/srv/maps"))
        )
        let drive = PathResolution.comparable(URL(fileURLWithPath: "/mnt/c/Maps"))
        XCTAssertEqual(drive == PathResolution.comparable(URL(fileURLWithPath: "/mnt/c/maps")), Platform.current.isWSL)
    }
    #endif

    #if os(Windows)
    /// Otherwise there would be 2 locks, one before the folder is made and one after.
    func testAFolderNotMadeYetIsOfTheRootOfItsDrive() throws {
        let volume = try XCTUnwrap(Win32Path.volume(of: Paths.home.nativePath))
        let folder = URL(fileURLWithPath: volume + "zz-kmap-\(UUID().uuidString)")
        XCTAssertFalse(FileTools.exists(folder))
        XCTAssertTrue(PathResolution.resolved(folder).hasPrefix(#"\\?\"#), PathResolution.resolved(folder))
    }
    #endif
}
