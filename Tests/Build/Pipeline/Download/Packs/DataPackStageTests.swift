import XCTest

@testable import kmap

final class DataPackStageTests: XCTestCase {
    private let news = DataPackNews(size: 10, lastModified: nil, published: nil)

    private var folder: URL!

    override func setUpWithError() throws { folder = try scratchFolder() }

    func testABuildThatReadsNoPackSkipsTheStage() throws {
        XCTAssertEqual(try run([]).status, .skipped)
    }

    func testAPackThatWillNotComeDownLeavesTheBuildToGoWithoutIt() throws {
        let pack = try self.pack(), stage = try run([pack])
        XCTAssertFalse(pack.isInstalled)
        XCTAssertEqual(stage.status, .done)
        XCTAssertEqual(stage.detail, "test pack: " + t("not downloaded"))
    }

    func testAnUpdateThatWillNotComeDownKeepsWhatIsHere() throws {
        let stage = try run([pack(bytes: 2_000_000)], [DataPackUpdate(pack: pack(), news: news)])
        XCTAssertNotNil(stage.startedAt, "running while it fetched, or it would be drawn as pending")
        XCTAssertEqual(stage.status, .done)
        XCTAssertEqual(stage.detail, t("kept what was already here"))
    }

    func testAStopDuringTheFetchIsPassedOn() throws {
        let build = PipelineFixture.context()
        build.control.cancel()
        let update = DataPackUpdate(pack: try pack(), news: news)
        XCTAssertThrowsError(try blocking { try await DataPackStage(context: build, packs: []).run([update]) }) {
            XCTAssertTrue($0 is CancellationError)
        }
    }

    // The loopback server is of POSIX sockets.
    #if !os(Windows)
    func testAPackTheBuildLacksIsFetchedAndKept() throws {
        let (server, gets) = try served(ZipFixture.archive([("x", Data(count: 1_100_000))]))
        defer { server.stop() }
        let pack = try self.pack(at: "http://127.0.0.1:\(server.port)/pack.zip"), stage = try run([pack])
        XCTAssertTrue(pack.isInstalled)
        XCTAssertEqual(gets.withLock { $0 }, 1)
        XCTAssertEqual(stage.status, .done)
        XCTAssertTrue(stage.detail.hasPrefix("test pack"), stage.detail)
    }

    func testAnUpdateThatCameIsNotAskedAboutUntilTheNextInterval() throws {
        let (server, _) = try served(ZipFixture.archive([("x", Data(count: 1_100_000))]))
        defer { server.stop() }
        let here = try pack(at: "http://127.0.0.1:\(server.port)/pack.zip", bytes: 2_000_000)
        let gone = try pack(bytes: 2_000_000)
        for (pack, isSettled) in [(gone, false), (here, true)] {
            let build = PipelineFixture.context(), before = build.settings.settings.dataChecked
            defer { build.settings.update { $0.dataChecked = before } }
            build.settings.update { $0.dataChecked = [:] }
            let update = DataPackUpdate(pack: pack, news: news)
            try blocking { try await DataPackStage(context: build, packs: [pack]).run([update]) }
            XCTAssertEqual(build.settings.settings.dataChecked["sea"] != nil, isSettled)
        }
    }

    func testAnInstalledPackIsFetchedOnlyForNews() throws {
        let (server, gets) = try served(ZipFixture.archive([("x", Data(count: 1_100_000))]))
        defer { server.stop() }
        let pack = try self.pack(at: "http://127.0.0.1:\(server.port)/pack.zip", bytes: 2_000_000)
        XCTAssertEqual(try run([pack]).status, .skipped)
        XCTAssertEqual(gets.withLock { $0 }, 0)
    }

    private func served(_ body: Data) throws -> (LoopbackServer, Locked<Int>) {
        let gets = Locked(0)
        let server = try LoopbackServer { request in
            let headers = [("Content-Length", "\(body.count)"), ("Accept-Ranges", "none")]
            guard request.method == "GET" else { return .init(status: 200, headers: headers) }
            gets.withLock { $0 += 1 }
            return .init(status: 200, headers: headers, body: body)
        }
        return (server, gets)
    }
    #endif

    private func pack(at url: String = "https://kmap.invalid/pack.zip", bytes: Int? = nil) throws -> DataPack {
        let file = folder.appendingPathComponent("pack.zip")
        if let bytes { try ZipFixture.whole(bytes: bytes).write(to: file) }
        return DataPack(id: .sea, url: try XCTUnwrap(URL(string: url)), file: file, what: "test pack", withoutIt: "")
    }

    /// - Returns: the stage as the board has it after.
    private func run(_ packs: [DataPack], _ updates: [DataPackUpdate] = []) throws -> BuildStage {
        let build = PipelineFixture.context {
            $0.generateSea = false
            $0.searchIndex = false
        }
        try blocking { try await DataPackStage(context: build, packs: packs).run(updates) }
        return try XCTUnwrap(build.board.stages.first { $0.id == .dataUpdate })
    }
}
