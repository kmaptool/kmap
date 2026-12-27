#if !os(Windows)
import XCTest

@testable import kmap

final class DownloadStageTests: XCTestCase {
    /// It begins as an extract does.
    private var body = Data()
    private let region = "test/fallback-\(UUID().uuidString.prefix(8))"
    private var server: ExtractServer!

    private var extract: URL { Paths.cachedExtract(forRegion: region) }

    private var damaged: Data {
        var bytes = body
        bytes.replaceSubrange(1000..<1064, with: Data(count: 64))
        return bytes
    }

    override func setUpWithError() throws {
        let source = try scratchFolder().appendingPathComponent("source.osm.pbf"), writer = try PBFWriter(to: source)
        writer.header(bbox: BBox(minLon: 34, minLat: 44, maxLon: 35, maxLat: 45))
        try writer.finish()
        body = try Data(contentsOf: source) + Data((0..<200_000).map { UInt8(truncatingIfNeeded: $0 &* 31 &+ 7) })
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

    /// The size is of the extract, not of the link.
    func testACachedLinkIsShownWithTheSizeOfItsExtract() async throws {
        _ = try await DownloadStage(context: context()).run()
        let elsewhere = try scratchFolder().appendingPathComponent("moved.osm.pbf")
        try FileTools.move(extract, to: elsewhere)
        try FileManager.default.createSymbolicLink(at: extract, withDestinationURL: elsewhere)
        let again = context()
        _ = try await DownloadStage(context: again).run()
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

    /// The stamp is no proof of it.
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

    #if canImport(Darwin)
    /// Open in another program, as a file on Windows may be.
    func testACopyThatCannotBeReplacedKeepsItsStampAndServes() async throws {
        let stamp = CacheStamp(size: Int64(body.count), lastModified: nil, md5: "an older one")
        try await cached(damaged, stamp: stamp)
        defer { try? FileManager.default.setAttributes([.immutable: false], ofItemAtPath: extract.path) }
        try FileManager.default.setAttributes([.immutable: true], ofItemAtPath: extract.path)
        let built = try await DownloadStage(context: context()).run()
        XCTAssertEqual(built, [extract])
        XCTAssertEqual(CacheStamp.read(besides: extract)?.md5, stamp.md5)
    }
    #endif

    /// While the next region comes, another kmap finds the first one damaged.
    func testARegionIsHeldAsSoonAsItIsTaken() async throws {
        _ = try await DownloadStage(context: context()).run()
        let other = region + "-2", second = Paths.cachedExtract(forRegion: other), extract = extract
        addTeardownBlock { FileTools.removeIfPresent([second, CacheStamp.url(for: second)]) }
        let both = PipelineFixture.context(workRoot: try scratchFolder()) {
            $0.region = self.mapped(self.region)
            $0.extraRegions = [self.mapped(other)]
        }
        server.meanwhile.withLock { $0 = { _ = SuspectExtract.putAside(extract) } }
        let taken = try await DownloadStage(context: both).run()
        XCTAssertEqual(taken, [extract, second])
        XCTAssertFalse(FileTools.exists(extract))
        let held = taken.map(ExtractPins(workDirectory: both.recipe.workDirectory).held)
        XCTAssertEqual(try held.map { try Data(contentsOf: $0) }, [body, body])
    }

    func testAStopDoesNotWaitForTheChecksum() async throws {
        server.isMute.withLock { $0 = true }
        let build = context(), run = Task { try await DownloadStage(context: build).run() }
        try await eventually("the download") {
            build.log.snapshot().contains { $0.text.contains("downloading extract") }
        }
        run.cancel()
        let result = try await settled(run, "the stopped stage", within: 5)
        XCTAssertThrowsError(try result.get()) { XCTAssertTrue($0 is CancellationError, "\($0)") }
    }

    private func context() -> BuildContext {
        PipelineFixture.context {
            $0.region = mapped(region)
            $0.outputDirectory = Paths.root.appendingPathComponent("out")
        }
    }

    private func mapped(_ id: String) -> Region {
        Region(id: id, name: "Fallback", parentID: nil, pbfURL: server.url, bbox: .empty, boxes: [])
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
