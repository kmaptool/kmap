#if !os(Windows)
import XCTest

@testable import kmap

final class TifDownloadTests: XCTestCase {
    private let body = Data((0..<50_000).map { UInt8(truncatingIfNeeded: $0) })
    private let cells = [cell(44, 34), cell(44, 35), cell(45, 34)]
    private let asked = Counter()

    func testATileThatIsNotThereIsOpenSea() async throws {
        let source = try source(), build = PipelineFixture.context()
        let arrivals = try await TifDownload(context: build, source: source, listed: false).run(cells, report: .silent)
        XCTAssertTrue(build.control.servers.hasAnswered(source.server.url("/")))
        XCTAssertEqual(arrivals.absent.count, 1)
        XCTAssertEqual(try Data(contentsOf: source.downloadedTif(cell(44, 34))), body)
        XCTAssertEqual(try Data(contentsOf: source.downloadedTif(cell(45, 34))), body)
        XCTAssertFalse(build.log.snapshot().contains { $0.text.contains("N44E035") })
    }

    func testARefusedTileOfTheSourcesOwnListIsNotSea() async throws {
        let source = try source(), build = PipelineFixture.context()
        let arrivals = try await TifDownload(context: build, source: source, listed: true).run(cells, report: .silent)
        XCTAssertEqual(arrivals.absent, [])
        XCTAssertEqual(arrivals.refused, [cell(44, 35)])
        XCTAssertTrue(build.log.snapshot().contains { $0.text.hasPrefix("N44E035: not received from the source") })
    }

    /// Another kmap may bring it during the wait.
    func testATileThatIsThereIsNotAskedFor() async throws {
        let source = try source()
        try FileTools.write(Data("here".utf8), to: source.downloadedTif(cell(44, 34)))
        _ = try await TifDownload(context: PipelineFixture.context(), source: source, listed: false)
            .run([cell(44, 34)], report: .silent)
        XCTAssertEqual(asked.value, 0)
        XCTAssertEqual(try Data(contentsOf: source.downloadedTif(cell(44, 34))), Data("here".utf8))
    }

    /// The user's folder of tiles may be gone.
    func testALinkToNothingGivesWayToTheTile() async throws {
        let source = try source(), tif = source.downloadedTif(cell(44, 34))
        try FileManager.default.createSymbolicLink(at: tif, withDestinationURL: tif.appendingPathExtension("gone"))
        let arrivals = try await TifDownload(context: PipelineFixture.context(), source: source, listed: false)
            .run([cell(44, 34)], report: .silent)
        XCTAssertEqual(arrivals.unsettled, [])
        XCTAssertEqual(FileTools.type(of: tif), .typeRegular)
        XCTAssertEqual(try Data(contentsOf: tif), body)
    }

    /// A file in the cache counts as whole.
    func testNothingHalfMadeStaysBeside() async throws {
        let source = try source()
        _ = try await TifDownload(context: PipelineFixture.context(), source: source, listed: false)
            .run(cells, report: .silent)
        XCTAssertEqual(
            Set(FolderListing.contents(of: source.tifCacheDirectory).map(\.lastPathComponent)),
            ["N44E034.tif", "N45E034.tif"]
        )
    }

    /// The refusal is of the file, so the others are downloaded.
    func testARefusedTileDoesNotStopTheOthers() async throws {
        let source = try source(status: 403)
        let arrivals = try await TifDownload(context: PipelineFixture.context(), source: source, listed: false)
            .run(cells, report: .silent)
        XCTAssertNil(arrivals.trouble)
        XCTAssertEqual(arrivals.refused, [cell(44, 35)])
        XCTAssertEqual(arrivals.unsettled, [])
        XCTAssertTrue(FileTools.exists(source.downloadedTif(cell(45, 34))))
        let unreached = arrivals.unreached(of: "Test")
        XCTAssertEqual(unreached.map(\.isCutShort), [false])
    }

    /// Earlier tiles are kept, and nothing is requested after the failure.
    func testAServerThatFailsEndsTheDownload() async throws {
        let source = try source(status: 501)
        let arrivals = try await TifDownload(context: PipelineFixture.context(), source: source, listed: false)
            .run(cells, report: .silent)
        XCTAssertNotNil(arrivals.trouble)
        XCTAssertTrue(arrivals.unsettled.contains(cell(44, 35)))
        XCTAssertEqual(arrivals.absent, [])
    }

    /// As a failure of the server, it would leave the tiles to the other sources.
    func testAStopIsNoFailureOfTheServer() async throws {
        let isAsked = Locked(false), (body, wanted) = (body, cells)
        let source = try source { request in
            isAsked.withLock { $0 = true }
            usleep(500_000)
            return .serving(body, to: request)
        }
        let run = Task {
            try await TifDownload(context: PipelineFixture.context(), source: source, listed: false)
                .run(wanted, report: .silent)
        }
        try await eventually("the request", within: 10) { isAsked.withLock { $0 } }
        run.cancel()
        do {
            _ = try await run.value
            XCTFail("stopped, and no failure")
        } catch {
            XCTAssertTrue(error is CancellationError, "\(error)")
        }
    }

    /// 2 builds with 1 cache.
    func testATileIsDownloadedOnce() async throws {
        let source = try source(), cells = [cell(44, 34)]
        try await withThrowingTaskGroup(of: Void.self) { group in
            for _ in 0..<2 {
                group.addTask {
                    let build = PipelineFixture.context()
                    let arrivals = try await TifDownload(context: build, source: source, listed: false)
                        .run(cells, report: .silent)
                    XCTAssertEqual(arrivals.unsettled, [])
                }
            }
            try await group.waitForAll()
        }
        XCTAssertEqual(asked.value, 2, "1 for each connection")
    }

    /// 1 answer, and the next is the tile.
    func testAPassingAnswerIsAskedAgain() async throws {
        let first = Counter(), body = body
        let source = try source { request in
            first.increment()
            return first.value == 1
                ? .init(status: 408, headers: [("Content-Length", "0")]) : .serving(body, to: request)
        }
        let arrivals = try await TifDownload(context: PipelineFixture.context(), source: source, listed: true)
            .run(cells, report: .silent)
        XCTAssertEqual(arrivals.fetched, cells)
    }

    func testATileOfAnotherLengthThanAnnouncedDoesNotStopTheOthers() async throws {
        let body = body
        let source = try source { request in
            let sent = request.method == "HEAD" ? Data() : body.prefix(40_000)
            let length = request.method == "HEAD" ? body.count : sent.count
            return .init(status: 200, headers: [("Content-Length", "\(length)")], body: Data(sent))
        }
        let arrivals = try await TifDownload(context: PipelineFixture.context(), source: source, listed: false)
            .run(cells, report: .silent)
        XCTAssertNil(arrivals.trouble)
        XCTAssertEqual(arrivals.refused, [cell(44, 35)])
        XCTAssertEqual(arrivals.fetched, [cell(44, 34), cell(45, 34)])
    }

    /// Its connections drop. The source goes on only where a single tile is known to be lost.
    func testOnlyATileLostAloneIsRefusedForItsConnection() async throws {
        let wanted = cell(44, 35)
        @Sendable func arrivals(isLost: Bool) async throws -> TileArrivals {
            let source = try source { _ in .init(status: 200, isDropped: true) }
            let build = PipelineFixture.context(), url = try XCTUnwrap(source.tileURL(wanted))
            // Few tries.
            build.control.servers.wasGivenUp(url)
            if isLost { build.control.servers.wasLost(only: url) }
            return try await TifDownload(context: build, source: source, listed: false).run([wanted], report: .silent)
        }
        async let cut = arrivals(isLost: false), lost = arrivals(isLost: true)
        let (ended, whole) = try await (cut, lost)
        XCTAssertNotNil(ended.trouble)
        XCTAssertEqual(ended.unsettled, [wanted])
        XCTAssertNil(whole.trouble)
        XCTAssertEqual(whole.refused, [wanted])
    }

    /// N44E035 is missing.
    private func source(status: Int = 404) throws -> TifTestSource {
        try source { _ in .init(status: status, headers: [("Content-Length", "0")]) }
    }

    /// - Parameter odd: the answer for N44E035.
    private func source(
        odd: @escaping @Sendable (LoopbackRequest) -> LoopbackReply
    ) throws -> TifTestSource {
        let (body, asked) = (body, asked)
        let server = try LoopbackServer { request in
            if request.method != "HEAD" { asked.increment() }
            guard !request.path.contains("N44E035") else { return odd(request) }
            return .serving(body, to: request)
        }
        let source = TifTestSource(server: server)
        Folders.ensure(source.tifCacheDirectory)
        addTeardownBlock {
            server.stop()
            FileTools.removeIfPresent(source.tifCacheDirectory)
        }
        return source
    }

    /// Another kmap converted it meanwhile and removed the download.
    func testATileConvertedDuringTheWaitIsNotAskedFor() async throws {
        let source = try source(), wanted = cell(44, 34), build = PipelineFixture.context()
        let assembling = source.tifCacheDirectory.appendingPathComponent("N44E034.assembling")
        var held: HeldLock? = try await Downloader(log: Log()).holdingDownload(of: assembling)
        let run = Task {
            try await TifDownload(context: build, source: source, listed: false).run([wanted], report: .silent)
        }
        try await eventually("the wait", within: 10) { !build.log.snapshot().isEmpty }
        Folders.ensure(source.cacheDirectory)
        addTeardownBlock { FileTools.removeIfPresent(source.cacheDirectory) }
        try FileTools.write(Data(count: source.grid.bytes), to: source.cachedTile(wanted))
        withExtendedLifetime(held) {}
        held = nil
        let arrivals = try await run.value
        XCTAssertEqual(arrivals.unsettled, [])
        XCTAssertEqual(asked.value, 0)
    }
}
#endif
