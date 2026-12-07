import XCTest

@testable import kmap

final class GEDTM30Tests: XCTestCase {
    private var source: GEDTM30 {
        var source = GEDTM30.v12
        source.nodes = 3
        return source
    }

    func testTheLayoutIsReadFromTheHeaderAndTheTagsAlone() async throws {
        let asked = Locked<[(Int64, Int)]>([])
        let layout = try await GEDTM30.layout(read: reader(GEDTMFixture.file(), asked: asked))
        XCTAssertEqual(layout.width, 6)
        XCTAssertEqual(layout.tilesAcross, 2)
        XCTAssertEqual(layout.tileCount, 4)
        XCTAssertEqual(layout.offsetSize, 8)
        XCTAssertEqual(layout.countSize, 4)
        XCTAssertEqual(layout.firstLon, 10, accuracy: 1e-9, "the pixel's centre, not its corner")
        XCTAssertEqual(layout.nodata, GEDTMFixture.nodata)
        // Nothing of the tiles or the index entries is read for this.
        let tileBytes = asked.withLock { $0 }.filter { $0.0 >= 16 && $0.0 < 16 + 40 }
        XCTAssertTrue(tileBytes.isEmpty)
    }

    func testANodeIsThePixelCentredOnIt() async throws {
        let layout = try await GEDTM30.layout(read: reader(GEDTMFixture.file(), asked: Locked([])))
        // Row 2, column 0.
        let corner = try layout.corner(lat: 44, lon: 10)
        XCTAssertEqual(corner.row, 2)
        XCTAssertEqual(corner.column, 0)
        // Rows 2 to 4 cross into the second row of tiles.
        XCTAssertEqual(try layout.tiles(lat: 44, lon: 10, nodes: 3), [0, 2])
        XCTAssertEqual(try layout.tiles(lat: -30, lon: 140, nodes: 3), [], "off the raster")
        // Cut by the south edge, so left to later sources.
        XCTAssertEqual(try layout.tiles(lat: 44, lon: 10, nodes: 5), [])
    }

    func testTheIndexIsReadOnlyAroundTheTilesWanted() async throws {
        XCTAssertEqual(GEDTM30.runs(of: [500, 1, 3, 2, 100]), [[1, 2, 3], [100], [500]])
        XCTAssertEqual(GEDTM30.runs(of: [0, 64]), [[0, 64]], "a gap of 64 entries is read through")
        let asked = Locked<[(Int64, Int)]>([])
        let read = reader(GEDTMFixture.file(), asked: asked)
        let layout = try await GEDTM30.layout(read: read)
        asked.withLock { $0 = [] }
        let spans = try await GEDTM30.spans(of: [2], in: layout, read: read)
        XCTAssertEqual(Set(spans.keys), [2])
        // 1 offset of 8 bytes and 1 count of 4, nothing either side.
        XCTAssertEqual(asked.withLock { $0 }.map(\.1).sorted(), [4, 8])
    }

    func testTheCellIsWrittenNodeByNodeWithTheHoleLeftAtZero() async throws {
        let data = GEDTMFixture.file()
        let read = reader(data, asked: Locked([]))
        let layout = try await GEDTM30.layout(read: read)
        let spans = try await GEDTM30.spans(of: [0, 2], in: layout, read: read)
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("gedtm-\(UUID()).hgt")
        defer { FileTools.removeIfPresent(url) }
        let ground = try source.write(lat: 44, lon: 10, layout: layout, to: url) { tile in
            guard let span = spans[tile] else { return nil }
            let from = Int(span.offset)
            return try GEDTM30.decode(data.subdata(in: from..<(from + span.count)), layout: layout)
        }
        XCTAssertEqual(ground, 8, "9 nodes, 1 of them a hole")
        let bytes = try [UInt8](Data(contentsOf: url))
        let heights = (0..<9).map { Int16(bitPattern: UInt16(bytes[$0 * 2]) << 8 | UInt16(bytes[$0 * 2 + 1])) }
        // Rows 2 to 4, columns 0 to 2; x.5 rounds away from zero.
        XCTAssertEqual(heights, [21, 22, -3, 31, 0, 33, 41, 42, 43])
    }

    func testACellOfNodataIsSeaAndWritesNothing() async throws {
        let data = GEDTMFixture.file(sea: true)
        let read = reader(data, asked: Locked([]))
        let layout = try await GEDTM30.layout(read: read)
        let spans = try await GEDTM30.spans(of: [0, 2], in: layout, read: read)
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("gedtm-\(UUID()).hgt")
        let ground = try source.write(lat: 44, lon: 10, layout: layout, to: url) { tile in
            let span = spans[tile]!
            let from = Int(span.offset)
            return try GEDTM30.decode(data.subdata(in: from..<(from + span.count)), layout: layout)
        }
        XCTAssertEqual(ground, 0)
        XCTAssertFalse(FileTools.exists(url))
    }

    func testARangeAnsweredFromElsewhereIsRefused() {
        XCTAssertTrue(RangeSession.serves("bytes 100-199/1000", asked: "bytes=100-199"))
        XCTAssertTrue(RangeSession.serves("bytes 100-999/1000", asked: "bytes=100-"))
        XCTAssertFalse(RangeSession.serves("bytes 0-99/1000", asked: "bytes=100-199"))
        XCTAssertTrue(RangeSession.serves("", asked: "bytes=100-199"), "unreadable is taken on trust")
        // Past the end would overfill the part; another total is another file.
        XCTAssertFalse(RangeSession.serves("bytes 100-999/1000", asked: "bytes=100-199"))
        XCTAssertTrue(RangeSession.serves("bytes 100-199/1000", asked: "bytes=100-199", total: 1000))
        XCTAssertFalse(RangeSession.serves("bytes 100-199/1200", asked: "bytes=100-199", total: 1000))
        XCTAssertTrue(RangeSession.serves("bytes 100-199/*", asked: "bytes=100-199", total: 1000))
    }

    func testTheWholeSizeARangeSpeaksOfIsRead() {
        XCTAssertEqual(RangeSession.wholeSize(in: "bytes 100-199/1200"), 1200)
        XCTAssertNil(RangeSession.wholeSize(in: "bytes 100-199/*"))
        XCTAssertNil(RangeSession.wholeSize(in: ""))
    }

    func testACellOutsideTheRasterHasAMarkOfItsOwn() {
        let source = GEDTM30.v12
        let outside = source.outsideMark(lat: 86, lon: 20), sea = source.seaMark(lat: 86, lon: 20)
        XCTAssertEqual(outside.lastPathComponent, "N86E020.v1.2.out")
        XCTAssertEqual(sea.lastPathComponent, "N86E020.v1.2.sea")
        var later = source
        later.edition = "v1.3"
        XCTAssertNotEqual(later.seaMark(lat: 86, lon: 20), sea)
        XCTAssertNotEqual(outside, sea)
        XCTAssertEqual(outside.deletingLastPathComponent(), source.cacheDirectory)
    }

    func testAFailedReadingIsPassedOnAndAGoodOneReturned() async throws {
        let answer = try await GEDTM30.parsing { 7 }
        XCTAssertEqual(answer, 7)
        do {
            _ = try await GEDTM30.parsing { () async throws -> Int in throw GEDTM30.Trouble.notTIFF }
            XCTFail("the failure was swallowed")
        } catch GEDTM30.Trouble.notTIFF {
            XCTAssertEqual(GEDTM30.keptReads, 0, "nothing read is kept after a failure")
        }
    }

    func testLeavingAMarkClearsTheUnnamedOneBeforeIt() throws {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent("kmap-marks-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: folder) }
        let old = folder.appendingPathComponent("N44E033.sea")
        let other = folder.appendingPathComponent("N44E034.sea")
        try FileTools.write(Data(), to: old)
        try FileTools.write(Data(), to: other)

        let mark = folder.appendingPathComponent("N44E033.v1.2.sea")
        try GEDTM30.v12.leave(mark)
        XCTAssertTrue(FileTools.exists(mark))
        XCTAssertFalse(FileTools.exists(old))
        XCTAssertTrue(FileTools.exists(other), "another cell's mark is not this one's to take")
    }

    func testATileListIsStaleAfterAMonth() {
        let now = Date(timeIntervalSince1970: 1_800_000_000)
        XCTAssertFalse(DEMTileList.isStale(modified: now.addingTimeInterval(-86400), now: now))
        XCTAssertFalse(DEMTileList.isStale(modified: now.addingTimeInterval(-29 * 86400), now: now))
        XCTAssertTrue(DEMTileList.isStale(modified: now.addingTimeInterval(-31 * 86400), now: now))
        XCTAssertTrue(DEMTileList.isStale(modified: nil, now: now))
        XCTAssertTrue(DEMTileList.isStale(modified: now.addingTimeInterval(3600), now: now), "dated ahead of the clock")
    }

    func testAFailedRefreshIsPutOffADay() throws {
        let file = FileManager.default.temporaryDirectory.appendingPathComponent("kmap-list-\(UUID().uuidString)")
        try FileTools.write(Data("x".utf8), to: file)
        defer { try? FileManager.default.removeItem(at: file) }
        let now = Date()
        DEMTileList.postpone(file, from: now)
        let modified = FileTools.modified(of: file)
        XCTAssertFalse(DEMTileList.isStale(modified: modified, now: now.addingTimeInterval(3600)))
        XCTAssertTrue(DEMTileList.isStale(modified: modified, now: now.addingTimeInterval(86400 + 60)))
    }

    func testOnlyStaleChunksAreDropped() throws {
        try XCTSkipIf(ProcessInfo.processInfo.environment["KMAP_ROOT"] != nil, "KMAP_ROOT names a real cache")
        let chunks = GEDTM30.v12.chunkDirectory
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
            try Data().write(to: file)
            if name != "5-5.deflate" {
                try FileDates.setModified(file, to: Date().addingTimeInterval(-30 * 86400))
            }
        }
        // A stale folder named like a chunk stays.
        try FileDates.setModified(
            chunks.appendingPathComponent("1-2.deflate"),
            to: Date().addingTimeInterval(-30 * 86400)
        )
        GEDTM30.v12.dropStaleChunks()
        for name in ["N01E001.tif", "notes.txt", "Photos/IMG.jpg", "5-5.deflate", "1-2.deflate/mine.txt"] {
            XCTAssertTrue(FileTools.exists(chunks.appendingPathComponent(name)), name)
        }
        for name in ["0-100.deflate", "0-9000.deflate.part0"] {
            XCTAssertFalse(FileTools.exists(chunks.appendingPathComponent(name)), name)
        }
    }

    private func reader(_ data: Data, asked: Locked<[(Int64, Int)]>) -> GEDTM30.Read {
        { offset, count in
            asked.withLock { $0.append((offset, count)) }
            let from = Int(offset), to = min(data.count, from + count)
            return data.subdata(in: from..<to)
        }
    }
}
