import XCTest

@testable import kmap

final class GEDTM30ChunksTests: XCTestCase {
    func testOnlyStaleChunksAreDropped() throws {
        try XCTSkipIf(ProcessInfo.processInfo.environment["KMAP_ROOT"] != nil, "KMAP_ROOT names a real cache")
        let chunks = GEDTM30Chunks().directory
        let names = [
            "0-100.deflate", "0-9000.deflate.part0", "N01E001.tif", "notes.txt", "Photos/IMG.jpg", "5-5.deflate",
            "1-2.deflate/mine.txt"
        ]
        addTeardownBlock {
            for name in names + ["Photos", "1-2.deflate"] {
                FileTools.removeIfPresent(chunks.appendingPathComponent(name))
            }
        }
        for name in names {
            let file = chunks.appendingPathComponent(name)
            try FileManager.default.createDirectory(
                at: file.deletingLastPathComponent(),
                withIntermediateDirectories: true
            )
            try Data(count: 3).write(to: file)
            if name != "5-5.deflate" {
                try FileDates.setModified(file, to: Date().addingTimeInterval(-30 * 86400))
            }
        }
        // A stale folder named like a chunk stays.
        try FileDates.setModified(
            chunks.appendingPathComponent("1-2.deflate"),
            to: Date().addingTimeInterval(-30 * 86400)
        )
        Folders.ensure(Paths.locks)
        var other = HeldLock(trying: DownloadLock.file(for: chunks))
        XCTAssertNotNil(other)
        XCTAssertEqual(GEDTM30Chunks().dropStale(), 0, "another kmap converts from them")
        other = nil
        XCTAssertEqual(GEDTM30Chunks().dropStale(), 6)
        for name in ["N01E001.tif", "notes.txt", "Photos/IMG.jpg", "5-5.deflate", "1-2.deflate/mine.txt"] {
            XCTAssertTrue(FileTools.exists(chunks.appendingPathComponent(name)), name)
        }
        for name in ["0-100.deflate", "0-9000.deflate.part0"] {
            XCTAssertFalse(FileTools.exists(chunks.appendingPathComponent(name)), name)
        }
    }

    func testNothingIsDroppedUnderALockThatDoesNotOpen() throws {
        try XCTSkipIf(ProcessInfo.processInfo.environment["KMAP_ROOT"] != nil, "KMAP_ROOT names a real cache")
        let chunks = GEDTM30Chunks(), old = chunks.file(GEDTM30Span(offset: 88, count: 3))
        let lock = DownloadLock.file(for: chunks.directory)
        addTeardownBlock { for file in [old, lock] { FileTools.removeIfPresent(file) } }
        try Folders.make(chunks.directory)
        try Data(count: 3).write(to: old)
        try FileDates.setModified(old, to: Date().addingTimeInterval(-30 * 86400))
        FileTools.removeIfPresent(lock)
        try Folders.make(lock)
        XCTAssertEqual(chunks.dropStale(), 0)
        XCTAssertTrue(FileTools.exists(old))
        FileTools.removeIfPresent(lock)
        XCTAssertEqual(chunks.dropStale(), 3)
    }

    func testAChunkCutShortIsNotThere() throws {
        try XCTSkipIf(ProcessInfo.processInfo.environment["KMAP_ROOT"] != nil, "KMAP_ROOT names a real cache")
        let chunks = GEDTM30Chunks(), span = GEDTM30Span(offset: 77, count: 10)
        addTeardownBlock { FileTools.removeIfPresent(chunks.file(span)) }
        XCTAssertFalse(chunks.has(span))
        try Folders.make(chunks.directory)
        for (size, isWhole) in [(0, false), (9, false), (10, true)] {
            try FileTools.write(Data(count: size), to: chunks.file(span))
            XCTAssertEqual(chunks.has(span), isWhole, "\(size)")
        }
        XCTAssertTrue(chunks.has(GEDTM30Span(offset: 5, count: 0)), "open sea")
    }

    func testAChunkIsKnownByItsPlaceInTheFile() {
        XCTAssertEqual(GEDTM30Chunks().file(GEDTM30Span(offset: 7, count: 100)).lastPathComponent, "7-100.deflate")
        for name in ["7-100.deflate", "7-100.deflate.part0", "7-100.deflate.layout"] {
            XCTAssertTrue(GEDTM30Chunks.isName(name), name)
        }
        for name in ["7.deflate", "7-.deflate", "a-100.deflate", "7-100.deflate.txt", "7-100", "7-100.zip"] {
            XCTAssertFalse(GEDTM30Chunks.isName(name), name)
        }
    }
}
