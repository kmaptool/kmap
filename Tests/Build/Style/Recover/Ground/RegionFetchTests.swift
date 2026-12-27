#if !os(Windows)
import XCTest

@testable import kmap

final class RegionFetchTests: WholeBuildTestCase {
    private var bytes: Data { server.body.withLock { $0 } }

    func testAnExtractIsFetchedCheckedAndStamped() async throws {
        let fetched = try await fetch()
        XCTAssertTrue(fetched)
        XCTAssertEqual(try Data(contentsOf: cachedExtract), bytes)
        XCTAssertEqual(CacheStamp.read(besides: cachedExtract)?.md5, MD5.hex(of: bytes))
        XCTAssertEqual(CacheStamp.read(besides: cachedExtract)?.lastModified, LoopbackServer.Reply.modified)
        let before = server.fetches.value
        _ = try await fetch()
        XCTAssertEqual(server.fetches.value, before)
    }

    func testTheDatedFileStandsInForABrokenAlias() async throws {
        server.latestIsGone.withLock { $0 = true }
        _ = try await fetch()
        XCTAssertEqual(try Data(contentsOf: cachedExtract), bytes)
        XCTAssertEqual(CacheStamp.read(besides: cachedExtract)?.md5, MD5.hex(of: bytes))
    }

    /// As in a build.
    func testAnExtractPublishedWhileItCameDownIsTaken() async throws {
        let md5 = server.md5, sum = MD5.hex(of: bytes)
        md5.withLock { $0 = "00000000000000000000000000000000" }
        server.meanwhile.withLock { $0 = { md5.withLock { $0 = sum } } }
        _ = try await fetch()
        XCTAssertEqual(CacheStamp.read(besides: cachedExtract)?.md5, sum)
    }

    func testAPageWithNoSumIsNoExtract() async throws {
        server.md5.withLock { $0 = nil }
        server.body.withLock { $0 = Data("<html>login</html>".utf8) }
        do {
            _ = try await fetch()
            XCTFail("the page is taken for an extract")
        } catch {
            guard case DownloadError.wrongKind = error else { return XCTFail("\(error)") }
        }
        XCTAssertFalse(FileTools.exists(cachedExtract))
    }

    func testAFetchWaitsForAClearOfTheCache() async throws {
        try await CacheClearWait.check(elevation: false) {
            _ = try await RegionFetch(downloader: Downloader(log: Log()), connections: 2).fetch([])
        }
    }

    func testADamagedCopyIsFetchedAgain() async throws {
        Paths.ensure(cachedExtract.deletingLastPathComponent())
        try FileTools.write(Data(repeating: 0, count: 4096), to: cachedExtract)
        _ = try await fetch()
        XCTAssertEqual(try Data(contentsOf: cachedExtract), bytes)
    }

    func testAWaitForTheCacheThatIsCancelledFetchesNothing() async throws {
        Paths.ensure(Paths.locks)
        var clear = HeldLock(trying: CacheClearing.inUseLock(elevation: false))
        XCTAssertEqual(clear?.isHeld, true)
        let region = recipe().region
        let waiting = Task {
            try await RegionFetch(downloader: Downloader(log: Log()), connections: 2).fetch([region])
        }
        waiting.cancel()
        let fetched = try await waiting.value
        clear = nil
        XCTAssertFalse(fetched)
        XCTAssertFalse(FileTools.exists(cachedExtract))
    }

    private func fetch() async throws -> Bool {
        try await RegionFetch(downloader: Downloader(log: Log()), connections: 2).fetch([recipe().region])
    }
}
#endif
