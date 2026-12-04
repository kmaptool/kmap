import XCTest

@testable import kmap

final class StyleFoldersTests: XCTestCase {
    func testOnlyKmapsOwnRecoveredFoldersAreKeptFromTheList() throws {
        let root = URL(fileURLWithPath: NSTemporaryDirectory()).appendingPathComponent("kmap-own-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: root) }
        let ours = root.appendingPathComponent("recovered-topo")
        let theirs = root.appendingPathComponent("recovered-by-hand")
        for folder in [ours, theirs] {
            try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
            try FileTools.write("highway=path [0x16 resolution 23]", to: folder.appendingPathComponent("lines"))
        }
        try FileTools.write("marker", to: ours.appendingPathComponent("kmap-version"))
        XCTAssertTrue(StyleFolders.isKmaps(ours))
        XCTAssertFalse(StyleFolders.isKmaps(theirs))
        XCTAssertTrue(StyleFolders.isKmaps(root.appendingPathComponent("kmap-base")))
    }

    func testASwappedOutFolderNamesItsOriginal() {
        for folder in [StyleFolders.base, StyleFolders.recovered(for: URL(fileURLWithPath: "/typ/My Map.txt"))] {
            let aside = StyleFolders.swappedOut(folder)
            XCTAssertTrue(aside.lastPathComponent.hasPrefix("."))
            XCTAssertEqual(StyleFolders.original(ofSwappedOut: aside)?.lastPathComponent, folder.lastPathComponent)
        }
        for name in ["recovered-mine.old", ".mine.old", ".kmap-base", "kmap-base"] {
            XCTAssertNil(StyleFolders.original(ofSwappedOut: URL(fileURLWithPath: "/styles/\(name)")), name)
        }
    }

    func testOnlyKmapsWorkingFoldersAreTemporary() {
        for folder in [StyleFolders.staging(for: "base"), StyleFolders.unpacking()] {
            XCTAssertTrue(StyleFolders.isTemporary(folder.lastPathComponent), folder.lastPathComponent)
            XCTAssertTrue(StyleFolders.isKmaps(folder))
        }
        // Of older versions.
        for name in ["unpack-1A2B3C4D", ".hideable-1A2B3C4D"] { XCTAssertTrue(StyleFolders.isTemporary(name), name) }
        for name in ["unpack-maps", "unpack-1A2B3C4", "kmap-base", "mine", ".lock", "mine-build-1"] {
            XCTAssertFalse(StyleFolders.isTemporary(name), name)
        }
    }
}
