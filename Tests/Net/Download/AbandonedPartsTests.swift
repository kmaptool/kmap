import XCTest

@testable import kmap

final class AbandonedPartsTests: XCTestCase {
    private var directory = URL(fileURLWithPath: "/tmp")

    override func setUpWithError() throws {
        directory = URL(fileURLWithPath: NSTemporaryDirectory())
            .appendingPathComponent("kmap-net-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
    }

    override func tearDownWithError() throws {
        try? FileManager.default.removeItem(at: directory)
    }

    private func makeFile(_ name: String, bytes: Int = 16) throws -> URL {
        let url = directory.appendingPathComponent(name)
        try FileTools.write(Data(repeating: 7, count: bytes), to: url)
        return url
    }

    #if !os(Windows)
    func testADownloadUnderWayBehindALinkIsNotAbandoned() async throws {
        let link = try scratchFolder().appendingPathComponent("link")
        try FileManager.default.createSymbolicLink(at: link, withDestinationURL: directory)
        let part = PartFiles(destination: directory.appendingPathComponent("file")).part(0)
        try FileTools.write(Data(count: 10), to: part)
        try FileDates.setModified(part, to: Date(timeIntervalSinceNow: -30 * .day))
        let through = link.appendingPathComponent("file")
        var held: HeldLock? = try await Downloader(log: Log()).holdingDownload(of: through)
        XCTAssertEqual(AbandonedParts.sweep(in: directory), 0)
        withExtendedLifetime(held) {}
        held = nil
        XCTAssertEqual(AbandonedParts.sweep(in: link), 10)
    }
    #endif

    /// Its first part has been whole for a long time.
    func testADownloadUnderWayIsNotAbandoned() async throws {
        let files = PartFiles(destination: directory.appendingPathComponent("file"))
        func plant(newest: TimeInterval) throws {
            for (index, age) in [30 * TimeInterval.day, newest].enumerated() {
                try FileTools.write(Data(count: 10), to: files.part(index))
                try FileManager.default.setAttributes(
                    [.modificationDate: Date(timeIntervalSinceNow: -age)],
                    ofItemAtPath: files.part(index).path
                )
            }
        }
        try plant(newest: .day)
        XCTAssertEqual(AbandonedParts.sweep(in: directory), 0)
        try plant(newest: 15 * .day)
        var held: HeldLock? = try await Downloader(log: Log()).holdingDownload(of: files.destination)
        XCTAssertEqual(AbandonedParts.sweep(in: directory), 0)
        withExtendedLifetime(held) {}
        held = nil
        XCTAssertEqual(AbandonedParts.sweep(in: directory), 20)
    }

    func testAWholeFileNotPutInPlaceGoesWhenItIsOld() async throws {
        let old = try makeFile("a.new"), fresh = try makeFile("b.new"),
            folder = directory.appendingPathComponent("c.new")
        try Folders.make(folder)
        for url in [old, folder] {
            try FileDates.setModified(url, to: Date(timeIntervalSinceNow: -15 * .day))
        }
        let files = [old, fresh, folder, directory.appendingPathComponent("none.new")]
        var held: HeldLock? = try await Downloader(log: Log()).holdingDownload(of: old)
        XCTAssertEqual(AbandonedParts.sweep(whole: files), 0)
        withExtendedLifetime(held) {}
        held = nil
        XCTAssertEqual(AbandonedParts.sweep(whole: files), 16)
        XCTAssertEqual(files.map(FileTools.exists), [false, true, true, false])
    }

    /// Then a running download cannot be ruled out.
    func testNothingIsSweptWithoutALock() throws {
        let part = try makeFile("region-z.osm.pbf.part0"), whole = try makeFile("region-z.new")
        let locks = [part.deletingPathExtension(), whole].map(DownloadLock.file)
        for lock in locks { try Folders.make(lock) }
        addTeardownBlock { locks.forEach(FileTools.removeIfPresent) }
        let later = Date(timeIntervalSinceNow: 30 * .day)
        XCTAssertEqual(AbandonedParts.sweep(in: directory, now: later), 0)
        XCTAssertEqual(AbandonedParts.sweep(whole: [whole], now: later), 0)
    }

    /// The parts are of a newer copy and will be resumed.
    func testPartsBesideAWholeFileStay() throws {
        let whole = try makeFile("region-a.osm.pbf")
        CacheStamp(size: 16, lastModified: "now", md5: nil).write(besides: whole)
        let part = try makeFile("region-a.osm.pbf.part0", bytes: 100)
        let layout = try makeFile("region-a.osm.pbf.layout", bytes: 8)

        XCTAssertEqual(AbandonedParts.sweep(in: directory), 0)
        let freed = AbandonedParts.sweep(in: directory, now: Date(timeIntervalSinceNow: 15 * .day))

        XCTAssertFalse(FileTools.exists(part))
        XCTAssertFalse(FileTools.exists(layout), "a layout goes with the last of its parts")
        XCTAssertTrue(FileTools.exists(whole), "the file itself is not a leftover")
        XCTAssertEqual(freed, 108)
    }

    /// A recent part without a finished file is a running download.
    func testATodaysPartIsLeftAloneWhenNothingFinishedBehindIt() throws {
        let part = try makeFile("region-b.osm.pbf.part0", bytes: 100)
        XCTAssertEqual(AbandonedParts.sweep(in: directory), 0)
        XCTAssertTrue(FileTools.exists(part))
    }

    func testAPartWithNothingBehindItIsClearedOnceItIsOldEnough() throws {
        let part = try makeFile("region-b.osm.pbf.part0", bytes: 100)
        let later = Date().addingTimeInterval(30 * 24 * 3600)
        XCTAssertEqual(AbandonedParts.sweep(in: directory, now: later), 100)
        XCTAssertFalse(FileTools.exists(part))
    }

    /// The layout is removed with the parts, not before.
    func testTheLayoutStaysWithTheParts() throws {
        let whole = try makeFile("region-c.osm.pbf.part0", bytes: 100)
        let kept = try makeFile("region-c.osm.pbf.part1", bytes: 100)
        let layout = try makeFile("region-c.osm.pbf.layout", bytes: 8)
        // Only part0 is old enough; part1 was touched just now.
        let old = Date().addingTimeInterval(-30 * 24 * 3600)
        try FileManager.default.setAttributes(
            [.modificationDate: old],
            ofItemAtPath: directory.appendingPathComponent("region-c.osm.pbf.part0").path
        )

        XCTAssertEqual(AbandonedParts.sweep(in: directory), 0)
        XCTAssertTrue([whole, kept, layout].allSatisfy(FileTools.exists))
        try FileManager.default.setAttributes([.modificationDate: old], ofItemAtPath: kept.path)
        XCTAssertEqual(AbandonedParts.sweep(in: directory), 208)
        XCTAssertFalse([whole, kept, layout].contains(where: FileTools.exists))
    }

    func testALayoutWithoutPartsGoesWhenItIsOld() throws {
        let layout = try makeFile("region-c.osm.pbf.layout", bytes: 8)
        XCTAssertEqual(AbandonedParts.sweep(in: directory), 0)
        XCTAssertTrue(FileTools.exists(layout))
        XCTAssertEqual(AbandonedParts.sweep(in: directory, now: Date().addingTimeInterval(30 * 24 * 3600)), 8)
        XCTAssertFalse(FileTools.exists(layout))
    }

    func testNothingButPartsIsTouched() throws {
        let extract = try makeFile("region-a.osm.pbf")
        let stamp = try makeFile("region-a.osm.pbf.stamp")
        let odd = try makeFile("notes.partly")
        let alsoOdd = try makeFile("archive.part")
        XCTAssertEqual(
            AbandonedParts.sweep(
                in: directory,
                now: Date().addingTimeInterval(365 * 24 * 3600)
            ),
            0
        )
        for url in [extract, stamp, odd, alsoOdd] { XCTAssertTrue(FileTools.exists(url), "\(url)") }
    }

    /// In a user's folder only the parts of kmap are removed, and none below its top.
    func testOnlyKmapsOwnPartsGoWhereAsked() throws {
        let later = Date().addingTimeInterval(30 * 24 * 3600)
        let ours = try makeFile("region-a.osm.pbf.part0", bytes: 10)
        let mine = try makeFile("video.mp4.part1", bytes: 10)
        let below = directory.appendingPathComponent("sub/region-b.osm.pbf.part0")
        try FileManager.default.createDirectory(
            at: below.deletingLastPathComponent(),
            withIntermediateDirectories: true
        )
        try FileTools.write("1234567890", to: below)
        let freed = AbandonedParts.sweep(in: directory, now: later, topOnly: true) {
            $0.lastPathComponent.hasPrefix("region")
        }
        XCTAssertEqual(freed, 10)
        XCTAssertFalse(FileTools.exists(ours))
        XCTAssertTrue(FileTools.exists(mine))
        XCTAssertTrue(FileTools.exists(below))
    }
}
