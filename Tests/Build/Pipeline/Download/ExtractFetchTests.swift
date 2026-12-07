#if !os(Windows)
import XCTest

@testable import kmap

final class ExtractFetchTests: WholeBuildTestCase {
    private var landing: URL { ExtractJob.landing(of: cachedExtract) }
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

    /// Or the next build fetches it all again.
    func testAnExtractWithNoSumIsStampedAnyway() async throws {
        server.md5.withLock { $0 = nil }
        let build = try await fetch()
        XCTAssertTrue(said(build, "no .md5 to be had"))
        XCTAssertEqual(CacheStamp.read(besides: cachedExtract)?.lastModified, LoopbackServer.Reply.modified)
        let again = try await fetch()
        XCTAssertEqual(again.board.status(of: .download), .skipped)
    }

    func testWhatAnotherKmapFetchedMeanwhileIsNotFetchedAgain() async throws {
        Paths.ensure(landing.deletingLastPathComponent())
        let held = Locked<HeldLock?>(try await Downloader(log: Log()).holdingDownload(of: landing))
        let build = context()
        let run = Task { try await DownloadStage(context: build).run() }
        try await eventually("the download") { said(build, "downloading extract") }
        try FileTools.write(bytes, to: cachedExtract)
        CacheStamp(size: Int64(bytes.count), lastModified: LoopbackServer.Reply.modified, md5: sum)
            .write(besides: cachedExtract)
        held.withLock { $0 = nil }
        _ = try await settled(run, "the download").get()
        XCTAssertEqual(server.fetches.value, 0)
        XCTAssertTrue(said(build, "another kmap has just downloaded it"))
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
