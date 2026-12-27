import XCTest

@testable import kmap

/// Clearing up after downloads that stopped.
final class PartFilesTests: XCTestCase {
    private var directory = URL(fileURLWithPath: "/tmp")

    override func setUpWithError() throws {
        directory = URL(fileURLWithPath: NSTemporaryDirectory())
            .appendingPathComponent("kmap-net-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
    }

    override func tearDownWithError() throws {
        try? FileManager.default.removeItem(at: directory)
    }

    /// Parts of these lengths, in order.
    private func plan(_ files: PartFiles, _ lengths: [Int64]) -> [RangeSessionPart] {
        var start: Int64 = 0
        return lengths.enumerated().map { index, length in
            defer { start += length }
            return RangeSessionPart(index: index, start: start, end: start + length - 1, url: files.part(index))
        }
    }

    private func makeFile(_ name: String, bytes: Int = 16) throws -> URL {
        let url = directory.appendingPathComponent(name)
        try FileTools.write(Data(repeating: 7, count: bytes), to: url)
        return url
    }

    /// Copies of 1 size differ by the date. A record without a date still counts.
    func testPartsOfAnotherCopyOfTheSameSizeGo() throws {
        let files = PartFiles(destination: directory.appendingPathComponent("x.osm.pbf"))
        try files.keepLayout(size: 100, count: 2, lastModified: "Mon, 05 Oct 2026 20:00:00 GMT")
        _ = try makeFile("x.osm.pbf.part0")
        try files.keepLayout(size: 100, count: 2, lastModified: "Mon, 05 Oct 2026 20:00:00 GMT")
        XCTAssertTrue(FileTools.exists(files.part(0)), "the same copy resumes")
        try files.keepLayout(size: 100, count: 2, lastModified: "Tue, 06 Oct 2026 20:00:00 GMT")
        XCTAssertFalse(FileTools.exists(files.part(0)), "another copy starts over")

        try FileTools.write("100/2\n", to: files.layout)
        _ = try makeFile("x.osm.pbf.part0")
        try files.keepLayout(size: 100, count: 2, lastModified: "Tue, 06 Oct 2026 20:00:00 GMT")
        XCTAssertTrue(FileTools.exists(files.part(0)), "an earlier kmap's record of the same layout")
    }

    /// An earlier kmap began another copy, or this one again, and left the joined file of the one
    /// before.
    func testAJoinedFileCountsOnlyUnderItsMark() throws {
        let files = PartFiles(destination: directory.appendingPathComponent("file"))
        let plan = plan(files, [10, 10, 10]), joined = files.destination.appendingPathExtension("joined")
        for record in ["30/3/old", "30/3/new", "30/3"] {
            try files.keepLayout(size: 30, count: 3, lastModified: "old")
            for index in 0...2 { try FileTools.write(Data(count: 10), to: files.part(index)) }
            XCTAssertThrowsError(try files.assemble(plan) { true })
            try files.keepLayout(size: 30, count: 3, lastModified: "old")
            XCTAssertEqual(files.held(of: plan), [10, 10, 10], "the same copy goes on")
            try FileTools.write(record + "\n", to: files.layout)
            try files.keepLayout(size: 30, count: 3, lastModified: record == "30/3/old" ? "old" : "new")
            XCTAssertFalse(FileTools.exists(joined), record)
            try files.discard()
        }
    }

    #if !os(Windows)
    /// Its bytes would be taken for those of the new copy.
    func testAPartThatStaysEndsTheDownload() throws {
        try XCTSkipIf(getuid() == 0, "rights do not stop root")
        let files = PartFiles(destination: directory.appendingPathComponent("file")), folder = directory
        try files.keepLayout(size: 20, count: 2, lastModified: "old")
        try FileTools.write(Data(count: 10), to: files.part(1))
        try FileManager.default.setAttributes([.posixPermissions: 0o555], ofItemAtPath: folder.path)
        defer { try? FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: folder.path) }
        XCTAssertThrowsError(try files.keepLayout(size: 20, count: 2, lastModified: "new"))
        XCTAssertThrowsError(try files.discard())
        XCTAssertEqual(try String(contentsOf: files.layout, encoding: .utf8), "20/2/old\n")
    }
    #endif

    #if !os(Windows)
    func testADownloadUnderWayBehindALinkIsNotAbandoned() async throws {
        let link = try scratchFolder().appendingPathComponent("link")
        try FileManager.default.createSymbolicLink(at: link, withDestinationURL: directory)
        let part = PartFiles(destination: directory.appendingPathComponent("file")).part(0)
        try FileTools.write(Data(count: 10), to: part)
        try FileDates.setModified(part, to: Date(timeIntervalSinceNow: -30 * .day))
        let through = link.appendingPathComponent("file")
        var held: HeldLock? = try await Downloader(log: Log()).holdingDownload(of: through)
        XCTAssertEqual(PartFiles.sweepAbandoned(in: directory), 0)
        withExtendedLifetime(held) {}
        held = nil
        XCTAssertEqual(PartFiles.sweepAbandoned(in: link), 10)
    }
    #endif

    /// Its first part is whole for long.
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
        XCTAssertEqual(PartFiles.sweepAbandoned(in: directory), 0)
        try plant(newest: 15 * .day)
        var held: HeldLock? = try await Downloader(log: Log()).holdingDownload(of: files.destination)
        XCTAssertEqual(PartFiles.sweepAbandoned(in: directory), 0)
        withExtendedLifetime(held) {}
        held = nil
        XCTAssertEqual(PartFiles.sweepAbandoned(in: directory), 20)
    }

    func testASinglePartThatCameUpShortIsRefusedNotInstalled() throws {
        // Without ranges a server may close early without an error, and the short part must not
        // pass for whole.
        _ = try makeFile("region-b.osm.pbf.part0", bytes: 16)
        let files = PartFiles(destination: directory.appendingPathComponent("region-b.osm.pbf"))
        XCTAssertThrowsError(try files.assemble(plan(files, [100]))) { error in
            guard case DownloadError.wrongLength(expected: 100, got: 16) = error else { return XCTFail("\(error)") }
        }
        XCTAssertFalse(FileTools.exists(directory.appendingPathComponent("region-b.osm.pbf")))
    }

    /// Stopped at each of its parts, and once more with a part appended only half.
    func testAJoinGoesOnWhereItStopped() throws {
        let lengths: [Int64] = [10, 20, 5, 10], whole = Data((0..<45).map { UInt8($0) })
        for stop in 0...3 {
            let files = PartFiles(destination: directory.appendingPathComponent("file\(stop)"))
            let plan = plan(files, lengths)
            for part in plan { try FileTools.write(whole[Int(part.start)...Int(part.end)], to: part.url) }
            var blocks = 0
            let join = {
                try files.assemble(plan) {
                    blocks += 1
                    return blocks == stop + 1
                }
            }
            if stop < 3 {
                XCTAssertThrowsError(try join()) { XCTAssertTrue($0 is CancellationError) }
                XCTAssertFalse(FileTools.exists(files.destination))
                XCTAssertTrue(files.hasParts)
                XCTAssertEqual(files.held(of: plan), lengths, "nothing to fetch")
                let left = FileTools.contents(of: directory).filter { $0.lastPathComponent.hasPrefix("file\(stop).") }
                XCTAssertEqual(left.reduce(0) { $0 + FileTools.size(of: $1) }, 45, "no byte is there twice")
                let joined = files.destination.appendingPathExtension("joined")
                let half = whole[Int(FileTools.size(of: joined))...].prefix(3)
                try FileTools.write(try Data(contentsOf: joined) + half, to: joined)
            }
            try join()
            XCTAssertEqual(try Data(contentsOf: files.destination), whole)
            XCTAssertFalse(files.hasParts)
        }
    }

    /// As after a loss of power.
    func testAJoinedFileCutShortIsFilledFromTheParts() throws {
        let files = PartFiles(destination: directory.appendingPathComponent("file"))
        let plan = plan(files, [10, 10]), joined = files.destination.appendingPathExtension("joined")
        let whole = Data((0..<20).map { UInt8($0) })
        try FileTools.write(whole.prefix(4), to: joined)
        try FileTools.write(whole.suffix(10), to: files.part(1))
        XCTAssertEqual(files.held(of: plan), [0, 10])
        try FileTools.write(whole.prefix(10), to: files.part(0))
        try files.assemble(plan)
        XCTAssertEqual(try Data(contentsOf: files.destination), whole)
        // Longer than the file, it is of nothing known.
        try FileTools.write(Data(count: 21), to: joined)
        XCTAssertEqual(files.held(of: plan), [0, 0])
        XCTAssertFalse(files.hasParts)
    }

    /// 1 too long and 1 too short add up to the size of the file.
    func testPartsOfOtherLengthsAreNotJoined() throws {
        let files = PartFiles(destination: directory.appendingPathComponent("file"))
        try FileTools.write(Data(count: 9), to: files.part(1))
        try FileTools.write(Data(count: 11), to: files.part(0))
        XCTAssertThrowsError(try files.assemble(plan(files, [10, 10]))) {
            guard case DownloadError.wrongLength(expected: 10, got: 11) = $0 else { return XCTFail("\($0)") }
        }
        XCTAssertFalse(FileTools.exists(files.destination))
    }

    /// An extract is of gigabytes.
    func testAJoinAndADigestTakeNoMemoryForTheWholeFile() throws {
        let files = PartFiles(destination: directory.appendingPathComponent("large")), half = 128 << 20
        for index in 0...1 {
            let part = try FileTools.openForWriting(files.part(index))
            try part.truncate(atOffset: UInt64(half))
            try part.close()
        }
        let before = Machine.memoryInUse()
        try files.assemble(plan(files, [Int64(half), Int64(half)]))
        XCTAssertNotNil(SHA256.hex(ofFileAt: files.destination))
        XCTAssertLessThan(Machine.memoryInUse() - before, Int64(half) / 2)
    }

    func testASinglePartOfTheRightSizeIsMovedIntoPlace() throws {
        _ = try makeFile("region-c.osm.pbf.part0", bytes: 16)
        let files = PartFiles(destination: directory.appendingPathComponent("region-c.osm.pbf"))
        try files.assemble(plan(files, [16]))
        XCTAssertEqual(FileTools.size(of: directory.appendingPathComponent("region-c.osm.pbf")), 16)
    }

    func testAFileStaysWhereAnotherDoesNotCome() throws {
        for lengths: [Int64] in [[10], [10, 10]] {
            let files = PartFiles(destination: directory.appendingPathComponent("file"))
            try FileTools.write("before", to: files.destination)
            for index in lengths.indices { try FileTools.write(Data(count: 9), to: files.part(index)) }
            XCTAssertThrowsError(try files.assemble(plan(files, lengths)))
            XCTAssertEqual(try Data(contentsOf: files.destination), Data("before".utf8))
        }
    }

    func testAWholeFileNotPutInPlaceGoesWhenItIsOld() async throws {
        let old = try makeFile("a.new"), fresh = try makeFile("b.new"),
            folder = directory.appendingPathComponent("c.new")
        try Paths.make(folder)
        for url in [old, folder] {
            try FileDates.setModified(url, to: Date(timeIntervalSinceNow: -15 * .day))
        }
        let files = [old, fresh, folder, directory.appendingPathComponent("none.new")]
        var held: HeldLock? = try await Downloader(log: Log()).holdingDownload(of: old)
        XCTAssertEqual(PartFiles.sweepAbandoned(whole: files), 0)
        withExtendedLifetime(held) {}
        held = nil
        XCTAssertEqual(PartFiles.sweepAbandoned(whole: files), 16)
        XCTAssertEqual(files.map(FileTools.exists), [false, true, true, false])
    }

    /// Then it is not known whether a download is under way.
    func testNothingIsSweptWithoutALock() throws {
        let part = try makeFile("region-z.osm.pbf.part0"), whole = try makeFile("region-z.new")
        let locks = [part.deletingPathExtension(), whole].map(DownloadLock.file)
        for lock in locks { try Paths.make(lock) }
        addTeardownBlock { locks.forEach(FileTools.removeIfPresent) }
        let later = Date(timeIntervalSinceNow: 30 * .day)
        XCTAssertEqual(PartFiles.sweepAbandoned(in: directory, now: later), 0)
        XCTAssertEqual(PartFiles.sweepAbandoned(whole: [whole], now: later), 0)
    }

    /// The parts are of a newer copy, and are gone on with.
    func testPartsBesideAWholeFileStay() throws {
        let whole = try makeFile("region-a.osm.pbf")
        CacheStamp(size: 16, lastModified: "now", md5: nil).write(besides: whole)
        let part = try makeFile("region-a.osm.pbf.part0", bytes: 100)
        let layout = try makeFile("region-a.osm.pbf.layout", bytes: 8)

        XCTAssertEqual(PartFiles.sweepAbandoned(in: directory), 0)
        let freed = PartFiles.sweepAbandoned(in: directory, now: Date(timeIntervalSinceNow: 15 * .day))

        XCTAssertFalse(FileTools.exists(part))
        XCTAssertFalse(FileTools.exists(layout), "a layout goes with the last of its parts")
        XCTAssertTrue(FileTools.exists(whole), "the file itself is not a leftover")
        XCTAssertEqual(freed, 108)
    }

    /// A recent part with nothing finished behind it is a download still running.
    func testATodaysPartIsLeftAloneWhenNothingFinishedBehindIt() throws {
        let part = try makeFile("region-b.osm.pbf.part0", bytes: 100)
        XCTAssertEqual(PartFiles.sweepAbandoned(in: directory), 0)
        XCTAssertTrue(FileTools.exists(part))
    }

    /// The same part, old enough to be a leftover.
    func testAPartWithNothingBehindItIsClearedOnceItIsOldEnough() throws {
        let part = try makeFile("region-b.osm.pbf.part0", bytes: 100)
        let later = Date().addingTimeInterval(30 * 24 * 3600)
        XCTAssertEqual(PartFiles.sweepAbandoned(in: directory, now: later), 100)
        XCTAssertFalse(FileTools.exists(part))
    }

    /// The layout goes with the parts, and not before.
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

        XCTAssertEqual(PartFiles.sweepAbandoned(in: directory), 0)
        XCTAssertTrue([whole, kept, layout].allSatisfy(FileTools.exists))
        try FileManager.default.setAttributes([.modificationDate: old], ofItemAtPath: kept.path)
        XCTAssertEqual(PartFiles.sweepAbandoned(in: directory), 208)
        XCTAssertFalse([whole, kept, layout].contains(where: FileTools.exists))
    }

    func testALayoutWithoutPartsGoesWhenItIsOld() throws {
        let layout = try makeFile("region-c.osm.pbf.layout", bytes: 8)
        XCTAssertEqual(PartFiles.sweepAbandoned(in: directory), 0)
        XCTAssertTrue(FileTools.exists(layout))
        XCTAssertEqual(PartFiles.sweepAbandoned(in: directory, now: Date().addingTimeInterval(30 * 24 * 3600)), 8)
        XCTAssertFalse(FileTools.exists(layout))
    }

    func testNothingButPartsIsTouched() throws {
        let extract = try makeFile("region-a.osm.pbf")
        let stamp = try makeFile("region-a.osm.pbf.stamp")
        let odd = try makeFile("notes.partly")
        let alsoOdd = try makeFile("archive.part")
        XCTAssertEqual(
            PartFiles.sweepAbandoned(
                in: directory,
                now: Date().addingTimeInterval(365 * 24 * 3600)
            ),
            0
        )
        for url in [extract, stamp, odd, alsoOdd] { XCTAssertTrue(FileTools.exists(url), "\(url)") }
    }

    /// In a folder of the person's only kmap's own parts go, and none below its top.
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
        let freed = PartFiles.sweepAbandoned(in: directory, now: later, topOnly: true) {
            $0.lastPathComponent.hasPrefix("region")
        }
        XCTAssertEqual(freed, 10)
        XCTAssertFalse(FileTools.exists(ours))
        XCTAssertTrue(FileTools.exists(mine))
        XCTAssertTrue(FileTools.exists(below))
    }

    func testADownloadsTailIsNothingALayoutOrNumberedPart() {
        for tail in ["", ".layout", ".joined", ".part0", ".part12"] {
            XCTAssertTrue(PartFiles.isDownloadTail(Substring(tail)), tail)
        }
        for tail in [".part", ".partx", ".layout.part0", ".part\u{0661}", ".bak", "part0"] {
            XCTAssertFalse(PartFiles.isDownloadTail(Substring(tail)), tail)
        }
    }
}
