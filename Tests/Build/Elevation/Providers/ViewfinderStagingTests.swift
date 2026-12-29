import XCTest

@testable import kmap

final class ViewfinderStagingTests: XCTestCase {
    /// The files of a killed fetch are removed after an hour. Tiles and a fresh unpacking stay.
    func testAKilledFetchsLeftoversAreSwept() throws {
        let cache = try scratchFolder()
        let old = Date().addingTimeInterval(-7200)
        for name in [
            "unpack-1A2B3C4D", "download-1A2B3C4D.zip", "download-1A2B3C4D.zip.part0",
            "download-1A2B3C4D.zip.layout", "unpack-FRESH000", "N44E033.hgt"
        ] {
            let entry = cache.appendingPathComponent(name)
            if name.hasPrefix("unpack-") {
                try FileManager.default.createDirectory(at: entry, withIntermediateDirectories: true)
            } else {
                try FileManager.default.createDirectory(at: cache, withIntermediateDirectories: true)
                try Data().write(to: entry)
            }
            if name != "unpack-FRESH000" {
                try FileDates.setModified(entry, to: old)
            }
        }
        ViewfinderStaging.removeAbandoned(among: FolderListing.contents(of: cache), in: cache)
        XCTAssertEqual(
            Set(try FileManager.default.contentsOfDirectory(atPath: cache.path)),
            ["unpack-FRESH000", "N44E033.hgt"]
        )
    }

    /// The parts of an archive are removed together, once none has changed for an hour.
    func testAnArchiveStillArrivingKeepsItsFinishedParts() throws {
        let folder = try scratchFolder()
        let old = Date().addingTimeInterval(-7200)
        for name in ["download-1A2B3C4D.zip.part1", "download-1A2B3C4D.zip.part2", "download-5E6F7A8B.zip.part1"] {
            try Data().write(to: folder.appendingPathComponent(name))
        }
        for name in ["download-1A2B3C4D.zip.part1", "download-5E6F7A8B.zip.part1"] {
            try FileDates.setModified(folder.appendingPathComponent(name), to: old)
        }
        ViewfinderStaging.removeAbandoned(among: FolderListing.contents(of: folder), in: folder)
        XCTAssertEqual(
            Set(try FileManager.default.contentsOfDirectory(atPath: folder.path)),
            ["download-1A2B3C4D.zip.part1", "download-1A2B3C4D.zip.part2"]
        )
    }

    /// Only the staging of kmap is removed, not files and folders with similar names.
    func testOnlyKmapsStagingGoes() throws {
        let folder = try scratchFolder()
        let old = Date().addingTimeInterval(-7200)
        let kept = [
            "download-1a2b3c4d.zip.notes.txt", "download-1a2b3c4d.zipper", "download-1a2b3c4d.zip.bak",
            "download-3a2b3c4d.zip.d/mine.txt"
        ]
        for name in kept + ["download-5a2b3c4d.zip"] {
            let file = folder.appendingPathComponent(name)
            try FileManager.default.createDirectory(
                at: file.deletingLastPathComponent(),
                withIntermediateDirectories: true
            )
            try Data().write(to: file)
        }
        for name in try FileManager.default.contentsOfDirectory(atPath: folder.path) {
            try FileDates.setModified(folder.appendingPathComponent(name), to: old)
        }
        ViewfinderStaging.removeAbandoned(among: FolderListing.contents(of: folder), in: folder)
        for name in kept { XCTAssertTrue(FileTools.exists(folder.appendingPathComponent(name)), name) }
        XCTAssertFalse(FileTools.exists(folder.appendingPathComponent("download-5a2b3c4d.zip")))
    }
}
