import XCTest

@testable import kmap

final class ExtractRepairTests: XCTestCase {
    private var directory = URL(fileURLWithPath: "/tmp")

    override func setUpWithError() throws {
        directory = URL(fileURLWithPath: NSTemporaryDirectory())
            .appendingPathComponent("kmap-repair-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
    }

    override func tearDownWithError() throws {
        try? FileManager.default.removeItem(at: directory)
    }

    func testOnlyAFailureToDecodeTheExtractPointsAtTheExtract() {
        XCTAssertTrue(ExtractRepair.isDamage(PBFError.truncated("a blob")))
        XCTAssertTrue(ExtractRepair.isDamage(Deflate.Failure.corrupt(Deflate.badData)))
        XCTAssertFalse(ExtractRepair.isDamage(BuildError.notDownloadable("x")))
        XCTAssertFalse(ExtractRepair.isDamage(DownloadError.badStatus(503)))
        XCTAssertFalse(ExtractRepair.isDamage(CancellationError()))
    }

    func testAnExtractDamagedWithoutChangingSizeIsFound() throws {
        let sound = try cachedExtract("sound.osm.pbf")
        let damaged = try cachedExtract("damaged.osm.pbf")
        let handle = try FileHandle(forWritingTo: damaged)
        try handle.seek(toOffset: 2048)
        try handle.write(contentsOf: Data(repeating: 0, count: 64))
        try handle.close()
        XCTAssertEqual(FileTools.size(of: damaged), 4096, "the size gives nothing away")

        XCTAssertEqual(ExtractRepair(context: PipelineFixture.context()).damaged(among: [sound, damaged]), [damaged])
    }

    func testAStoppedHashCondemnsNothing() throws {
        let build = PipelineFixture.context(), sound = try cachedExtract("a.osm.pbf")
        build.control.cancel()
        XCTAssertEqual(ExtractRepair(context: build).damaged(among: [sound]), [])
    }

    func testSoundExtractsLeaveTheFailureToWhoeverCausedIt() throws {
        let extracts = [try cachedExtract("a.osm.pbf"), try cachedExtract("b.osm.pbf")]
        XCTAssertTrue(ExtractRepair(context: PipelineFixture.context()).damaged(among: extracts).isEmpty)
    }

    func testAnExtractWithNoRecordedChecksumIsFetchedAgain() throws {
        // Only a new download shows it.
        let unknown = try cachedExtract("no-md5.osm.pbf", stamped: false)
        XCTAssertEqual(ExtractRepair(context: PipelineFixture.context()).damaged(among: [unknown]), [unknown])
    }

    func testWhereNothingIsDamagedTheStageIsAsItWas() async throws {
        let build = PipelineFixture.context(), whole = try cachedExtract("whole.osm.pbf")
        build.board.set(.download, .skipped, "cached")
        build.board.set(.split, .running, "cutting")
        let fetched = try await ExtractRepair(context: build).refetch(among: [whole])
        XCTAssertNil(fetched)
        XCTAssertEqual(build.board.status(of: .download), .skipped)
        XCTAssertEqual(build.board.detail(of: .download), "cached")
        XCTAssertEqual(build.board.status(of: .split), .running)
    }

    /// They would keep their spinners beside the download.
    func testTheStagesAtWorkGoBackWhileItIsFetchedAgain() async throws {
        let build = PipelineFixture.context(), bad = try cachedExtract("bad.osm.pbf")
        try FileTools.write(Data(repeating: 8, count: 4096), to: bad)
        build.board.set(.split, .running, "cutting")
        do {
            _ = try await ExtractRepair(context: build).refetch(among: [bad])
            XCTFail("the region has no address")
        } catch {
            guard case BuildError.notDownloadable = error else { return XCTFail("\(error)") }
        }
        XCTAssertEqual(build.board.status(of: .split), .pending)
        XCTAssertTrue(FileTools.exists(bad), "put back")
    }

    /// Another kmap has fetched a new one: the build read the damaged one all the same.
    func testTheCopyThatWasReadIsJudgedAndASoundOneStays() async throws {
        let build = PipelineFixture.context(workRoot: directory), extract = try cachedExtract("a.osm.pbf")
        let sound = try Data(contentsOf: extract)
        try FileTools.write(Data(repeating: 8, count: 4096), to: extract)
        XCTAssertTrue(ExtractPins(workDirectory: build.recipe.workDirectory).pin(extract))
        FileTools.removeIfPresent(extract)
        try FileTools.write(sound, to: extract)
        XCTAssertEqual(ExtractRepair(context: build).damaged(among: [extract]), [extract])
        let stamp = CacheStamp.read(besides: extract)
        do {
            _ = try await ExtractRepair(context: build).refetch(among: [extract])
            XCTFail("the region has no address")
        } catch {
            guard case BuildError.notDownloadable = error else { return XCTFail("\(error)") }
        }
        XCTAssertEqual(CacheStamp.read(besides: extract), stamp, "not put aside")
        XCTAssertTrue(build.log.snapshot().contains { $0.text == "just downloaded by another kmap process" })
    }

    private func cachedExtract(_ name: String, stamped: Bool = true) throws -> URL {
        let url = directory.appendingPathComponent(name)
        try FileTools.write(Data(repeating: 7, count: 4096), to: url)
        CacheStamp(
            size: 4096,
            lastModified: "then",
            md5: stamped ? try FileMD5.of(url) : nil
        ).write(besides: url)
        return url
    }
}
