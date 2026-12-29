import XCTest

@testable import kmap

/// The clearing after stopped downloads.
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

    /// An earlier kmap began another copy, or this one again, and left the old joined file.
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
    /// Its bytes would count as those of the new copy.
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

    /// Stopped at each of its parts, and once more with a part only half appended.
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
                let left = FolderListing.contents(of: directory).filter {
                    $0.lastPathComponent.hasPrefix("file\(stop).")
                }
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
        // Longer than the file, so unusable.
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
        let before = MachineMemory.peak
        try files.assemble(plan(files, [Int64(half), Int64(half)]))
        XCTAssertNotNil(SHA256.hex(ofFileAt: files.destination))
        XCTAssertLessThan(MachineMemory.peak - before, Int64(half) / 2)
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

    func testADownloadsTailIsNothingALayoutOrNumberedPart() {
        for tail in ["", ".layout", ".joined", ".part0", ".part12"] {
            XCTAssertTrue(PartFiles.isDownloadTail(Substring(tail)), tail)
        }
        for tail in [".part", ".partx", ".layout.part0", ".part\u{0661}", ".bak", "part0"] {
            XCTAssertFalse(PartFiles.isDownloadTail(Substring(tail)), tail)
        }
    }
}
