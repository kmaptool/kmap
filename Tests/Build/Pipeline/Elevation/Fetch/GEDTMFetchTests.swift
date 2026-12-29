#if !os(Windows)
import XCTest

@testable import kmap

final class GEDTMFetchTests: ReliefTestCase {
    private let asked = Counter()
    private var source: GEDTM30!

    override func setUpWithError() throws {
        try super.setUpWithError()
        try serve(GEDTMFixture.file())
    }

    func testTheTilesUnderACellAreFetchedConvertedAndLetGo() async throws {
        let build = try await fetch(last: true)
        XCTAssertEqual(FileTools.size(of: source.cachedTile(cell(44, 10))), Int64(HGTGrid.oneArcSecond.bytes))
        XCTAssertEqual(chunks(), [])
        XCTAssertEqual(build.board.status(of: .elevation), .done)
        let before = asked.value
        _ = try await fetch()
        XCTAssertEqual(asked.value, before, "not even the index")
    }

    /// The index is read again, the tiles are not.
    func testTheTilesOfACellThatFailedAreKept() async throws {
        try XCTSkipIf(getuid() == 0, "rights do not stop root")
        _ = try await fetch()
        let whole = asked.value, tile = source.cachedTile(cell(44, 10)), folder = source.cacheDirectory
        try FileManager.default.removeItem(at: tile)
        try FileManager.default.setAttributes([.posixPermissions: 0o555], ofItemAtPath: folder.path)
        defer { try? FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: folder.path) }
        let build = try await fetch()
        XCTAssertTrue(build.log.snapshot().contains { $0.text.contains("could not be converted") })
        let kept = chunks().count
        XCTAssertGreaterThan(kept, 0)
        try FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: folder.path)
        let before = asked.value
        _ = try await fetch()
        XCTAssertLessThanOrEqual(asked.value - before, whole - kept)
        XCTAssertTrue(FileTools.exists(tile))
        XCTAssertEqual(chunks(), [])
    }

    /// 2 cells may be on it, and the damage is reported for each.
    func testADamagedChunkIsFetchedAgain() async throws {
        try XCTSkipIf(getuid() == 0, "rights do not stop root")
        let folder = source.cacheDirectory, tile = source.cachedTile(cell(44, 10))
        Folders.ensure(folder)
        try FileManager.default.setAttributes([.posixPermissions: 0o555], ofItemAtPath: folder.path)
        defer { try? FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: folder.path) }
        _ = try await fetch()
        try FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: folder.path)
        let chunk = try XCTUnwrap(chunks().first)
        try FileTools.write(Data(count: Int(FileTools.size(of: chunk))), to: chunk)
        let build = try await fetch()
        let words = ErrorWords.of(GEDTM30Trouble.truncated)
        XCTAssertTrue(build.log.snapshot().contains { $0.text.hasSuffix("could not be converted — \(words)") })
        XCTAssertFalse(FileTools.exists(tile))
        let before = asked.value
        _ = try await fetch()
        XCTAssertTrue(FileTools.exists(tile))
        XCTAssertGreaterThan(asked.value - before, 1, "the index too: the file may be another by now")
    }

    /// As after a power loss. Found before the conversion.
    func testAChunkCutShortIsFetchedAgainAtOnce() async throws {
        try XCTSkipIf(getuid() == 0, "rights do not stop root")
        let folder = source.cacheDirectory
        Folders.ensure(folder)
        try FileManager.default.setAttributes([.posixPermissions: 0o555], ofItemAtPath: folder.path)
        defer { try? FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: folder.path) }
        _ = try await fetch()
        try FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: folder.path)
        for (index, chunk) in chunks().enumerated() {
            let size = Int(FileTools.size(of: chunk))
            try FileTools.write(Data(count: index % 2 == 0 ? 0 : size / 2), to: chunk)
        }
        _ = try await fetch()
        XCTAssertTrue(FileTools.exists(source.cachedTile(cell(44, 10))))
        XCTAssertEqual(chunks(), [])
    }

    func test2BuildsAtOnceFetchATileOnce() async throws {
        _ = try await fetch()
        FileTools.removeIfPresent(source.cacheDirectory)
        let first = asked.value
        _ = try await fetch()
        FileTools.removeIfPresent(source.cacheDirectory)
        let second = asked.value
        async let one = fetch()
        async let other = fetch()
        _ = try await (one, other)
        XCTAssertEqual(asked.value - second, second - first)
        XCTAssertEqual(chunks(), [])
    }

    /// 2 cells with chunks in common, and the server refuses 1 of a cell.
    func testAChunkThatDoesNotComeCostsItsOwnCells() async throws {
        let file = GEDTMFixture.file(across: 8), index = try await GEDTM30Index(GEDTMFile(file)).layout
        let one = try index.tiles(under: cell(44, 10)), other = try index.tiles(under: cell(44, 11))
        let shared = Set(one).intersection(other)
        XCTAssertFalse(shared.isEmpty)
        let spans = try await GEDTM30Index(GEDTMFile(file)).spans(of: Set(one + other))
        // The last one requested.
        let refused = try XCTUnwrap(spans[try XCTUnwrap(other.max())]?.offset), isRefusing = Locked(true)
        let asked = asked
        try serve { request in
            asked.increment()
            guard isRefusing.withLock({ $0 }), request.header("Range")?.hasPrefix("bytes=\(refused)-") == true else {
                return .serving(file, to: request)
            }
            usleep(500_000)
            return .init(status: 404, headers: [("Content-Length", "0")])
        }
        let (_, unreached) = try await fetch(to: 11.8)
        XCTAssertTrue(source.has(cell(44, 10)))
        XCTAssertEqual(unreached.map(\.cells), [[cell(44, 11)]])
        XCTAssertEqual(unreached.map(\.isCutShort), [true])
        let kept = Set(chunks().map(\.lastPathComponent))
        XCTAssertTrue(kept.isSuperset(of: shared.map { source.chunks.file(spans[$0]!).lastPathComponent }))
        XCTAssertTrue(
            kept.isDisjoint(with: Set(one).subtracting(other).map { source.chunks.file(spans[$0]!).lastPathComponent })
        )
        isRefusing.withLock { $0 = false }
        let (_, left) = try await fetch(to: 11.8)
        XCTAssertTrue(left.isEmpty)
        XCTAssertTrue(source.has(cell(44, 11)))
        XCTAssertEqual(chunks(), [])
    }

    /// The index was read from it a moment before. The first chunk is requested, and then all.
    func testAnOutageAfterTheIndexIsWaitedFor() async throws {
        let file = GEDTMFixture.file(), away = Locked<Date?>(nil)
        try serve { request in
            let ends = (request.header("Range") ?? "").dropFirst(6).split(separator: "-").compactMap { Int($0) }
            let isChunk = ends.count == 2 && ends[1] - ends[0] > 2000
            let isAway = away.withLock { since in
                if isChunk, since == nil { since = Date() }
                return since.map { Date().timeIntervalSince($0) < 20 } ?? false
            }
            return isAway ? .init(status: 200, isDropped: true) : .serving(file, to: request)
        }
        let (_, unreached) = try await fetch(to: 10.8)
        XCTAssertTrue(unreached.isEmpty)
        XCTAssertTrue(source.has(cell(44, 10)))
    }

    /// Otherwise a map with all its cells would wait for the whole download of another.
    func testCellsThatAreAllKnownWaitForNoLock() async throws {
        try Folders.make(source.cacheDirectory)
        try source.marks.leaveSea(cell(44, 10))
        try Folders.make(source.chunks.directory)
        let lock = try await Downloader(log: Log()).holdingDownload(of: source.chunks.directory)
        defer { withExtendedLifetime(lock) {} }
        let ended = Locked(false)
        let run = Task {
            _ = try await fetch()
            ended.withLock { $0 = true }
        }
        defer { run.cancel() }
        try await eventually("the end", within: 10) { ended.withLock { $0 } }
    }

    /// While the index is read, and while the chunks come.
    func testAStopIsNoFailureOfTheSource() async throws {
        let file = GEDTMFixture.file()
        for isOfChunks in [false, true] {
            let isAsked = Locked(false)
            try serve { request in
                let ends = (request.header("Range") ?? "").dropFirst(6).split(separator: "-").compactMap { Int($0) }
                if (ends.count == 2 && ends[1] - ends[0] > 2000) == isOfChunks {
                    isAsked.withLock { $0 = true }
                    usleep(500_000)
                }
                return .serving(file, to: request)
            }
            let run = Task { _ = try await fetch() }
            try await eventually("the request", within: 10) { isAsked.withLock { $0 } }
            run.cancel()
            do {
                try await run.value
                XCTFail("stopped, and no failure")
            } catch {
                XCTAssertTrue(error is CancellationError, "\(error)")
            }
        }
    }

    /// 1 chunk is refused. The build fails there, and the stage with it.
    func testADownloadWithoutAChunkIsNotFinished() async throws {
        let file = GEDTMFixture.file()
        try serve { request in
            let ends = (request.header("Range") ?? "").dropFirst(6).split(separator: "-").compactMap { Int($0) }
            guard ends.count == 2, ends[1] - ends[0] > 2000 else { return .serving(file, to: request) }
            return .init(status: 404, headers: [("Content-Length", "0")])
        }
        let build = try await fetch(last: true)
        XCTAssertEqual(build.board.status(of: .elevation), .running)
    }

    /// The cells marked as sea or outside the source need no index.
    func testOfAnIndexThatFailsTheKnownCellsAreNotMissed() async throws {
        try Folders.make(source.cacheDirectory)
        try source.marks.leaveSea(cell(44, 10))
        try source.marks.leaveOutside(cell(44, 11))
        try serve { _ in .init(status: 404, headers: [("Content-Length", "0")]) }
        let (_, unreached) = try await fetch(to: 12.8)
        XCTAssertEqual(unreached.map(\.cells), [[cell(44, 12)], [cell(44, 11)]])
        XCTAssertEqual(unreached.map(\.isCutShort), [true, false])
    }

    /// The header came, but the places of the tiles do not.
    func testACellFoundOutsideIsNotMissedWhereTheIndexFails() async throws {
        let file = GEDTMFixture.file(), places = try await GEDTM30Index(GEDTMFile(file)).layout.tileOffsets.offset
        try serve { request in
            request.header("Range")?.hasPrefix("bytes=\(places)-") == true
                ? .init(status: 404, headers: [("Content-Length", "0")]) : .serving(file, to: request)
        }
        let (_, unreached) = try await fetch(from: 10.2, to: 12.8)
        XCTAssertEqual(unreached.map(\.isCutShort), [true, false])
        XCTAssertTrue(Set(unreached[0].cells).isDisjoint(with: unreached[1].cells), "\(unreached.map(\.cells))")
        XCTAssertTrue(unreached[0].cells.contains(cell(44, 10)))
    }

    /// The tiles are at other places then.
    func testAFileReplacedMeanwhileIsReadAnew() async throws {
        let file = Locked(GEDTMFixture.file())
        try serve { .serving(file.withLock { $0 }, to: $0) }
        _ = try await fetch()
        file.withLock { $0 = GEDTMFixture.file(shift: 5000) }
        FileTools.removeIfPresent(source.cacheDirectory)
        let (_, unreached) = try await fetch(to: 10.8)
        XCTAssertFalse(source.has(cell(44, 10)), "the places are of the file before")
        XCTAssertEqual(unreached.map(\.isCutShort), [true])
        XCTAssertEqual(chunks().map(FileTools.size), chunks().map { _ in 0 })
        _ = try await fetch()
        XCTAssertTrue(source.has(cell(44, 10)))
    }

    /// The new file has the same heights in other places. Replaced at each request in turn, after
    /// another build has dropped the cached ranges.
    func testAFileReplacedAtAnyMomentGivesNoTileOfBoth() async throws {
        let first = GEDTMFixture.file(), later = GEDTMFixture.file(shift: 5000), tile = source.cachedTile(cell(44, 10))
        _ = try await fetch()
        let requests = asked.value, whole = try Data(contentsOf: tile)
        XCTAssertGreaterThan(requests, 2)
        for last in 1..<requests {
            FileTools.removeIfPresent(source.cacheDirectory)
            let count = Counter(), own = Locked<GEDTM30?>(nil)
            try serve { request in
                count.increment()
                own.withLock { $0 }?.file.forget()
                return .serving(count.value > last ? later : first, to: request)
            }
            own.withLock { $0 = source }
            let (_, unreached) = try await fetch(to: 10.8)
            let made = try? Data(contentsOf: tile)
            XCTAssertEqual(unreached.map(\.isCutShort), made == nil ? [true] : [], "after \(last)")
            if let made { XCTAssertTrue(made == whole, "after \(last)") }
        }
    }

    /// Otherwise every build would request it again.
    func testACellWithNothingInItIsRemembered() async throws {
        try serve(GEDTMFixture.file(sea: true))
        let sea = try await fetch()
        XCTAssertTrue(FileTools.exists(source.marks.sea(cell(44, 10))))
        XCTAssertTrue(sea.log.snapshot().contains { $0.text.contains("1 open sea") })
        let outside = try await fetch(lon: 50)
        XCTAssertTrue(FileTools.exists(source.marks.outside(cell(44, 50))))
        XCTAssertTrue(outside.log.snapshot().contains { $0.text.contains("1 cell(s) lie outside") })
        // Beside cells that are converted.
        let mixed = try await fetch(from: 10.2, to: 11.8)
        XCTAssertEqual(mixed.unreached.map(\.cells), [[cell(44, 11)]])
        // Also in a build that reads no index.
        for _ in 0..<2 {
            let (_, unreached) = try await fetch(from: 50.2, to: 50.8)
            XCTAssertEqual(unreached.map(\.cells), [[cell(44, 50)]])
            XCTAssertNil(unreached.first?.trouble)
        }
    }

    private func serve(_ file: Data) throws {
        let asked = asked
        try serve { request in
            asked.increment()
            return .serving(file, to: request)
        }
    }

    private func serve(_ respond: @escaping @Sendable (LoopbackRequest) -> LoopbackReply) throws {
        let server = try LoopbackServer(respond: respond)
        source = GEDTM30(url: server.url("/gedtm.tif"))
        addTeardownBlock { [source] in
            server.stop()
            if let source { FileTools.removeIfPresent(source.chunks.directory) }
        }
    }

    private func fetch(last: Bool = false, lon: Double = 10) async throws -> BuildContext {
        try await fetch(last: last, from: lon + 0.2, to: lon + 0.8).build
    }

    private func fetch(
        last: Bool = false,
        from west: Double = 10.2,
        to east: Double
    ) async throws -> (build: BuildContext, unreached: [UnreachedCells]) {
        let box = BBox(minLon: west, minLat: 44.2, maxLon: east, maxLat: 44.8)
        var recipe = context("gedtm1").recipe
        recipe.region = Region(id: "test/ged", name: "Ged", parentID: nil, pbfURL: nil, bbox: box, boxes: [box])
        let build = PipelineFixture.context(recipe), relief = Relief(build)
        build.board.set(.elevation, .running)
        let unreached = try await GEDTMFetch(
            context: build,
            relief: relief,
            progress: ElevationProgress(context: build, relief: relief, extractBytes: 0),
            source: source
        )
        .run(FetchStep(index: 0, endsDownloads: last, report: .silent))
        return (build, unreached)
    }

    private func chunks() -> [URL] { FolderListing.contents(of: source.chunks.directory) }
}
#endif
