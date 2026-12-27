#if !os(Windows)
import XCTest

@testable import kmap

final class ExtractFetchTests: WholeBuildTestCase {
    private var landing: URL { ExtractLanding.file(for: cachedExtract) }
    private var bytes: Data { server.body.withLock { $0 } }
    private var sum: String { MD5.hex(of: bytes) }

    func testAWholeFileAStoppedRunLeftIsOnlyChecked() async throws {
        Paths.ensure(landing.deletingLastPathComponent())
        try FileTools.write(bytes, to: landing)
        let build = try await fetch()
        XCTAssertEqual(server.fetches.value, 0)
        XCTAssertEqual(try Data(contentsOf: cachedExtract), bytes)
        XCTAssertTrue(said(build, "not fetched again"))
        XCTAssertEqual(CacheStamp.read(besides: cachedExtract)?.md5, sum)
    }

    func testAFileOfAnotherSumLeftThereIsFetchedOver() async throws {
        Paths.ensure(landing.deletingLastPathComponent())
        try FileTools.write(Data("an older extract".utf8), to: landing)
        _ = try await fetch()
        XCTAssertEqual(try Data(contentsOf: cachedExtract), bytes)
    }

    func testAnExtractPublishedWhileItCameDownIsTaken() async throws {
        let (md5, sum) = (server.md5, sum)
        md5.withLock { $0 = "00000000000000000000000000000000" }
        server.meanwhile.withLock { $0 = { md5.withLock { $0 = sum } } }
        _ = try await fetch()
        XCTAssertEqual(CacheStamp.read(besides: cachedExtract)?.md5, sum)
    }

    func testAnExtractOfAnotherSumIsNotTaken() async throws {
        server.md5.withLock { $0 = "00000000000000000000000000000000" }
        do {
            _ = try await fetch()
            XCTFail("took what was not published")
        } catch {
            guard case DownloadError.checksumMismatch = error else { return XCTFail("\(error)") }
        }
        XCTAssertFalse(FileTools.exists(landing))
        XCTAssertFalse(FileTools.exists(cachedExtract))
    }

    /// A mirror that hung on it may answer later.
    func testAMissingSumIsAskedForOnceMore() async throws {
        let (md5, sum) = (server.md5, sum)
        md5.withLock { $0 = nil }
        server.meanwhile.withLock { $0 = { md5.withLock { $0 = sum } } }
        let build = try await fetch()
        XCTAssertTrue(said(build, "checksum verified"))
        XCTAssertEqual(CacheStamp.read(besides: cachedExtract)?.md5, sum)
    }

    /// It is of the check by then.
    func testTheProgressLineIsNotWrittenAfterTheDownload() async throws {
        let isMute = server.isMute, size = bytes.count, landing = landing
        server.md5.withLock { $0 = nil }
        server.meanwhile.withLock { $0 = { isMute.withLock { $0 = true } } }
        let build = context()
        let run = Task { try await DownloadStage(context: build).run() }
        try await eventually("the extract") { FileTools.size(of: landing) == size }
        try await Task.sleep(nanoseconds: 5 * StageBoard.progressTick)
        build.board.detail(.download, "the check")
        try await Task.sleep(nanoseconds: 5 * StageBoard.progressTick)
        XCTAssertEqual(build.board.detail(of: .download), "the check")
        isMute.withLock { $0 = false }
        _ = try await settled(run, "the download").get()
    }

    /// It was published between the question and the download.
    func testTheStampHasTheDateOfTheFileThatCame() async throws {
        let later = "Wed, 07 Oct 2026 20:00:00 GMT"
        server.dates.withLock { $0.append(later) }
        _ = try await fetch()
        XCTAssertEqual(CacheStamp.read(besides: cachedExtract)?.lastModified, later)
    }

    /// Or an older one that a proxy offers later is taken for a newer.
    func testACheckedCopyKeepsItsDateWhereTheServerTellsNone() async throws {
        _ = try await fetch()
        server.headFails.withLock { $0 = true }
        for (recorded, date) in [(sum, LoopbackServer.Reply.modified), (nil, nil)] {
            CacheStamp(size: Int64(bytes.count), lastModified: LoopbackServer.Reply.modified, md5: recorded)
                .write(besides: cachedExtract)
            let build = try await fetch()
            XCTAssertTrue(said(build, "cached extract is current"))
            XCTAssertEqual(CacheStamp.read(besides: cachedExtract)?.lastModified, date)
        }
    }

    /// Or the next build fetches it all again.
    func testAnExtractWithNoSumIsStampedAnyway() async throws {
        server.md5.withLock { $0 = nil }
        let build = try await fetch()
        XCTAssertTrue(said(build, "no .md5 to be had"))
        XCTAssertEqual(CacheStamp.read(besides: cachedExtract)?.lastModified, LoopbackServer.Reply.modified)
        let again = try await fetch()
        XCTAssertEqual(again.board.status(of: .download), .skipped)
    }

    /// The page of a network that needs a login. The copy in the cache is older and good.
    func testAPageWithNoSumIsNoExtract() async throws {
        server.md5.withLock { $0 = nil }
        server.body.withLock { $0 = Data("<html>login</html>".utf8) }
        do {
            _ = try await fetch()
            XCTFail("the page is taken for an extract")
        } catch {
            guard case DownloadError.wrongKind = error else { return XCTFail("\(error)") }
        }
        XCTAssertFalse(FileTools.exists(landing))
        XCTAssertFalse(FileTools.exists(cachedExtract))
    }

    func testWhatAnotherKmapFetchedMeanwhileIsNotFetchedAgain() async throws {
        try await fetchAfterAnother(dated: LoopbackServer.Reply.modified)
    }

    /// Proxies of a mirror differ, and this one still has the extract before.
    func testANewerExtractOfAnotherKmapStays() async throws {
        try await fetchAfterAnother(dated: "Fri, 01 Jan 2100 00:00:00 GMT")
    }

    /// The mirror gave nothing on the file. The copy there at the start was not enough.
    func testWhatAnotherKmapFetchedFromASilentMirrorIsTaken() async throws {
        for (hasOld, comes) in [(false, true), (true, true), (true, false)] {
            let build = context(), server = server!
            FileTools.removeIfPresent(cachedExtract)
            if hasOld { try FileTools.write("old", to: cachedExtract) }
            Paths.ensure(landing.deletingLastPathComponent())
            let held = Locked<HeldLock?>(try await Downloader(log: Log()).holdingDownload(of: landing))
            let job = ExtractJob(
                region: build.recipe.regions[0],
                source: server.url,
                destination: cachedExtract,
                label: "",
                part: { $0 },
                bytesAfter: 0
            )
            let run = Task {
                var job = job
                return try await ExtractFetch(context: build, progress: ExtractProgress(context: build)).run(&job)
            }
            try await eventually("the wait") { said(build, "another kmap") }
            if comes {
                try FileTools.write(bytes, to: cachedExtract)
                CacheStamp(size: Int64(bytes.count), lastModified: LoopbackServer.Reply.modified, md5: nil)
                    .write(besides: cachedExtract)
            } else {
                // Put back by a repair that failed.
                SuspectExtract.undate(cachedExtract, CacheStamp(size: 3, lastModified: nil, md5: nil))
            }
            held.withLock { $0 = nil }
            let isFetched = try await settled(run, "the download").get()
            XCTAssertEqual(isFetched, !comes, "\(hasOld)")
            XCTAssertEqual(server.fetches.value > 0, !comes)
        }
    }

    private func fetchAfterAnother(dated modified: String) async throws {
        Paths.ensure(landing.deletingLastPathComponent())
        let held = Locked<HeldLock?>(try await Downloader(log: Log()).holdingDownload(of: landing))
        let build = context()
        let run = Task { try await DownloadStage(context: build).run() }
        try await eventually("the download") { said(build, "downloading extract") }
        try FileTools.write(bytes, to: cachedExtract)
        CacheStamp(size: Int64(bytes.count), lastModified: modified, md5: sum)
            .write(besides: cachedExtract)
        held.withLock { $0 = nil }
        _ = try await settled(run, "the download").get()
        XCTAssertEqual(server.fetches.value, 0)
        XCTAssertTrue(said(build, "just downloaded by another kmap process"))
        XCTAssertTrue(build.control.servers.hasAnswered(server.url), "it told of the file")
    }

    /// An outage between 2 extracts is waited out as one within an extract.
    func testTheDownloadsOfABuildKnowTheServersOfEachOther() async throws {
        let control = BuildControl(), file = try scratchFolder().appendingPathComponent("file")
        try await control.makeDownloader(Log()).download(url: server.url, to: file, connections: 1)
        XCTAssertTrue(control.servers.hasAnswered(server.url))
    }

    /// The answer from before the first region is old by the last.
    func testAServerThatIsGoneStaysSoForTheNextExtract() async throws {
        Paths.ensure(landing.deletingLastPathComponent())
        try FileTools.write(bytes, to: landing)
        let build = context(), sum = sum
        var job = ExtractJob(
            region: build.recipe.regions[0],
            source: server.url,
            destination: cachedExtract,
            label: "",
            part: { $0 },
            bytesAfter: 0,
            expected: Task { sum }
        )
        let probe = await ExtractProbe.ask(server.url, server: build.control.servers)
        XCTAssertTrue(build.control.servers.hasAnswered(server.url))
        job.remote = probe.source?.info
        XCTAssertNotNil(job.remote)
        build.control.servers.wasGivenUp(server.url)
        _ = try await ExtractFetch(context: build, progress: ExtractProgress(context: build)).run(&job)
        XCTAssertFalse(build.control.servers.hasAnswered(server.url))
    }

    private func fetch() async throws -> BuildContext {
        let build = context()
        _ = try await DownloadStage(context: build).run()
        return build
    }

    private func said(_ build: BuildContext, _ words: String) -> Bool {
        build.log.snapshot().contains { $0.text.contains(words) }
    }
}
#endif
