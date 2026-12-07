#if !os(Windows)
import XCTest

@testable import kmap

final class DownloadStageTests: XCTestCase {
    private let body = Data((0..<200_000).map { UInt8(truncatingIfNeeded: $0 &* 31 &+ 7) })
    private let region = "test/fallback-\(UUID().uuidString.prefix(8))"
    private var server: ExtractServer!

    private var extract: URL { Paths.cachedExtract(forRegion: region) }

    private var damaged: Data {
        var bytes = body
        bytes.replaceSubrange(100..<164, with: Data(count: 64))
        return bytes
    }

    override func setUpWithError() throws {
        server = try ExtractServer(body)
        addTeardownBlock { [extract] in
            for url in [extract, CacheStamp.url(for: extract), extract.appendingPathExtension("suspect")] {
                FileTools.removeIfPresent(url)
            }
            FileTools.removeIfPresent(SuspectExtract.keptStamp(besides: extract))
        }
    }

    override func tearDown() { server?.stop() }

    func testACurrentCachedCopyLeavesTheStageWithNoWork() async throws {
        let first = context()
        _ = try await DownloadStage(context: first).run()
        XCTAssertEqual(first.board.status(of: .download), .done)
        let again = context()
        _ = try await DownloadStage(context: again).run()
        XCTAssertEqual(again.board.status(of: .download), .skipped)
        XCTAssertEqual(again.board.detail(of: .download), t("cached") + " · " + Fmt.bytes(Int64(body.count)))
    }

    func testAnUnreachableServerSaysSoOnTheSkippedStage() async throws {
        _ = try await DownloadStage(context: context()).run()
        let again = context()
        server.stop()
        _ = try await DownloadStage(context: again).run()
        XCTAssertEqual(again.board.status(of: .download), .skipped)
        XCTAssertEqual(
            again.board.detail(of: .download),
            t("cached") + " · " + Fmt.bytes(Int64(body.count)) + " · " + t("server not reached")
        )
    }

    func testANewerExtractWithNoChecksumIsDownloadedWithBothDatesSaid() async throws {
        let older = "Mon, 05 Oct 2026 20:00:00 GMT"
        try await cached(damaged, stamp: CacheStamp(size: Int64(body.count), lastModified: older, md5: nil))
        server.md5.withLock { $0 = nil }
        let again = context()
        let fetched = try await DownloadStage(context: again).run()
        XCTAssertEqual(try Data(contentsOf: fetched[0]), body)
        let said = again.log.snapshot().map(\.text)
        XCTAssertTrue(
            said.contains {
                $0.contains("published \(LoopbackServer.Reply.modified), the cached one is from \(older)")
            },
            "\(said)"
        )
    }

    func testAStaleHashedCopyLeavesTheBarToTheDownload() async throws {
        try await cached(damaged, stamp: CacheStamp(size: Int64(body.count), lastModified: nil, md5: nil))
        let again = context()
        let atFetch = Locked<Double?>(nil)
        server.meanwhile.withLock {
            $0 = { atFetch.withLock { $0 = again.board.stages.first { $0.id == .download }?.fraction ?? 0 } }
        }
        let fetched = try await DownloadStage(context: again).run()
        XCTAssertEqual(try Data(contentsOf: fetched[0]), body)
        XCTAssertEqual(atFetch.withLock { $0 } ?? 1, 0, accuracy: 1e-9)
    }

    /// The stamp cannot vouch for it.
    func testACopyThatIsHashedFillsTheStage() async throws {
        try await cached(body, stamp: CacheStamp(size: Int64(body.count), lastModified: nil, md5: nil))
        let again = context()
        _ = try await DownloadStage(context: again).run()
        XCTAssertEqual(again.board.status(of: .download), .done)
        XCTAssertEqual(again.board.stages.first { $0.id == .download }?.fraction ?? 0, 1, accuracy: 1e-9)
    }

    func testADamagedCopyIsNeverTheFallback() async throws {
        let published = MD5.hex(of: body)
        try await cached(damaged, stamp: CacheStamp(size: Int64(body.count), lastModified: nil, md5: published))
        server.failing.withLock { $0 = true }
        do {
            _ = try await DownloadStage(context: context()).run()
            XCTFail("built from a copy found damaged")
        } catch {}
    }

    /// The copy's stamp loses its date, so the next build hashes it.
    func testACopyFoundDamagedStopsVouching() async throws {
        let published = MD5.hex(of: body)
        try await cached(
            damaged,
            stamp: CacheStamp(size: Int64(body.count), lastModified: LoopbackServer.Reply.modified, md5: published)
        )
        server.headFails.withLock { $0 = true }
        server.failing.withLock { $0 = true }
        do {
            _ = try await DownloadStage(context: context()).run()
            XCTFail("built from a copy found damaged")
        } catch {}
        XCTAssertNil(CacheStamp.read(besides: extract)?.lastModified)
        server.headFails.withLock { $0 = false }
        server.failing.withLock { $0 = false }
        let fetched = try await DownloadStage(context: context()).run()
        XCTAssertEqual(try Data(contentsOf: fetched[0]), body)
    }

    func testAStaleCopyIsStillTheFallback() async throws {
        try await cached(damaged, stamp: CacheStamp(size: Int64(body.count), lastModified: nil, md5: "an older one"))
        server.failing.withLock { $0 = true }
        let fallen = try await DownloadStage(context: context()).run()
        XCTAssertEqual(fallen, [extract])
    }

    func testACopyPutBackMeanwhileIsNotTheFallback() async throws {
        let published = MD5.hex(of: body)
        try await cached(
            damaged,
            stamp: CacheStamp(size: Int64(body.count), lastModified: LoopbackServer.Reply.modified, md5: published)
        )
        _ = SuspectExtract.putAside(extract)
        XCTAssertFalse(FileTools.exists(extract))
        let extract = extract
        server.meanwhile.withLock { $0 = { SuspectExtract.settle(besides: extract) } }
        server.failing.withLock { $0 = true }
        do {
            _ = try await DownloadStage(context: context()).run()
            XCTFail("built from a copy put back meanwhile")
        } catch {}
        XCTAssertNil(CacheStamp.read(besides: extract)?.lastModified, "put back, its stamp vouches for nothing")
    }

    /// It is not the copy the check saw.
    func testACopyReplacedMeanwhileIsNotTheFallback() async throws {
        try await cached(
            damaged,
            stamp: CacheStamp(
                size: Int64(body.count),
                lastModified: "Mon, 05 Oct 2026 20:00:00 GMT",
                md5: "an older one"
            )
        )
        let extract = extract
        server.meanwhile.withLock {
            $0 = {
                _ = SuspectExtract.putAside(extract)
                SuspectExtract.settle(besides: extract)
            }
        }
        server.failing.withLock { $0 = true }
        do {
            _ = try await DownloadStage(context: context()).run()
            XCTFail("fell back on a copy replaced meanwhile")
        } catch {}
    }

    private func context() -> BuildContext {
        PipelineFixture.context {
            $0.region = Region(
                id: region,
                name: "Fallback",
                parentID: nil,
                pbfURL: server.url,
                bbox: .empty,
                boxes: []
            )
            $0.outputDirectory = Paths.root.appendingPathComponent("out")
        }
    }

    private func cached(_ bytes: Data, stamp: CacheStamp) async throws {
        let fetched = try await DownloadStage(context: context()).run()
        XCTAssertEqual(fetched, [extract])
        XCTAssertEqual(try Data(contentsOf: extract), body)
        try FileTools.write(bytes, to: extract)
        stamp.write(besides: extract)
    }
}
#endif
