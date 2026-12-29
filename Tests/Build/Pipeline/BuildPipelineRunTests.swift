#if !os(Windows)
import XCTest

@testable import kmap

final class BuildPipelineRunTests: WholeBuildTestCase {
    private var suspect: URL { cachedExtract.appendingPathExtension("suspect") }

    func testABuildClearsWhatAKilledOneLeft() async throws {
        let killed = folder.appendingPathComponent("out/2026-10-05_crimea_plain")
        let copy = SideNames.copy(of: killed.appendingPathComponent("a.img"))
        Folders.ensure(killed)
        try FileTools.write("x", to: copy)
        try FileDates.setModified(copy, to: Date().addingTimeInterval(-.day))
        await pipeline().run()
        XCTAssertFalse(FileTools.exists(killed))
    }

    /// The log would have another folder than that of the map.
    func testTheFolderInTheLogIsThatOfTheMap() async throws {
        let build = pipeline(), folder = build.recipe.outputFolder.url
        Folders.ensure(folder)
        let copy = SideNames.copy(of: folder.appendingPathComponent("a.img"))
        try FileTools.write("x", to: copy)
        try FileDates.setModified(copy, to: Date().addingTimeInterval(-.day))
        await build.run()
        let named = build.log.snapshot().filter { $0.text.contains(folder.lastPathComponent) }
        XCTAssertFalse(named.isEmpty)
        XCTAssertFalse(named.contains { $0.text.contains(folder.lastPathComponent + "-2") })
    }

    func testABuildLeavesItsMapAndNoWork() async throws {
        let build = pipeline { $0.format = .both }
        await build.run()
        let end = build.snapshot()
        XCTAssertNil(end.failure)
        XCTAssertTrue(end.finished)
        XCTAssertEqual(end.outputs.map(\.name), [build.recipe.names.file(), build.recipe.names.gmap])
        XCTAssertTrue(end.outputs.allSatisfy { FileTools.exists($0.url) })
        XCTAssertFalse(FileTools.exists(build.recipe.workDirectory))
        XCTAssertEqual(end.overall, 1, accuracy: 1e-9)
        build.context.board.set(.split, .running, "late")
        XCTAssertEqual(build.context.board.status(of: .split), .done, "the board is closed")
    }

    func testAFolderOfOnesOwnIsWarnedOfOnce() async throws {
        let build = pipeline { $0.hidden = ["natural=peak"] }
        await build.run()
        XCTAssertNil(build.snapshot().failure)
        XCTAssertEqual(build.log.snapshot().filter { $0.text.contains("is your own rule folder") }.count, 1)
    }

    func testAStopAfterTheEndKeepsTheResult() async throws {
        let build = pipeline()
        await build.run()
        build.cancel()
        XCTAssertFalse(build.snapshot().cancelled)
        XCTAssertNil(build.snapshot().failure)
        XCTAssertFalse(build.log.snapshot().contains { $0.text == "cancelling…" })
    }

    func testTheFolderIsFreeOnceTheEndIsSeen() async throws {
        let build = pipeline()
        build.start()
        try await eventually("the end") { build.snapshot().finished }
        XCTAssertNotNil(HeldLock(trying: FolderLock.url(FolderLock.workPrefix, for: build.recipe.workDirectory)))
        let next = pipeline()
        await next.run()
        XCTAssertNil(next.snapshot().failure)
        XCTAssertNotEqual(build.snapshot().outputs.map(\.url), next.snapshot().outputs.map(\.url))
    }

    func testAFailedBuildLeavesItsWorkToTheNext() async throws {
        try mkgmap.on(.compile, "echo 'SEVERE something broke'; exit 3")
        let build = pipeline()
        await build.run()
        XCTAssertNotNil(build.snapshot().failure)
        XCTAssertFalse(build.snapshot().cancelled)
        XCTAssertEqual(build.context.board.status(of: .compile), .failed)
        XCTAssertTrue(FileTools.exists(build.recipe.workDirectory.appendingPathComponent("tiles")))
        XCTAssertFalse(FileTools.exists(build.recipe.workDirectory.appendingPathComponent("extracts")))
        XCTAssertTrue(said(build, "until a later build clears them"))
    }

    func testACancelStopsMkgmap() async throws {
        try mkgmap.on(.compile, "touch \"$D/started\"; sleep 30")
        let build = pipeline(), started = mkgmap.folder.appendingPathComponent("started")
        let run = Task { await build.run() }
        try await eventually("mkgmap") { FileTools.exists(started) }
        let asked = Date()
        build.cancel()
        _ = try await settled(run, "the stop")
        XCTAssertLessThan(Date().timeIntervalSince(asked), 10)
        XCTAssertTrue(build.snapshot().cancelled)
        XCTAssertEqual(build.context.board.detail(of: .compile), t("cancelled"))
    }

    /// The folder of the map from another build stays as it is.
    func testABuildThatMadeNoFolderLeavesNone() async throws {
        let build = pipeline { $0.workRoot = self.folder.appendingPathComponent("mine") }
        Folders.ensure(build.recipe.workDirectory)
        try FileTools.write("mine", to: build.recipe.workDirectory.appendingPathComponent("thesis.doc"))
        mkgmap.settings.overrideForRun { $0.keepWorkFiles = true }
        await build.run()
        XCTAssertEqual(
            build.snapshot().failure,
            ErrorWords.of(BuildError.workFolderNotKmaps(PathText.display(build.recipe.workDirectory)))
        )
        XCTAssertEqual(
            try FileManager.default.contentsOfDirectory(atPath: build.recipe.workDirectory.path),
            ["thesis.doc"]
        )
    }

    func testACopyAKilledRunPutAsideIsTakenUpAgain() async throws {
        let bytes = server.body.withLock { $0 }
        Folders.ensure(cachedExtract.deletingLastPathComponent())
        try FileTools.write(bytes, to: suspect)
        CacheStamp(size: Int64(bytes.count), lastModified: LoopbackReply.modified, md5: MD5.hex(of: bytes))
            .write(besides: cachedExtract)
        try FileTools.move(CacheStamp.url(for: cachedExtract), to: SuspectExtract.keptStamp(besides: cachedExtract))
        let build = pipeline()
        await build.run()
        XCTAssertNil(build.snapshot().failure)
        XCTAssertEqual(server.fetches.value, 0)
        XCTAssertFalse(FileTools.exists(suspect))
    }

    func testAnExtractThatWentBadIsFetchedAgainOnce() async throws {
        await pipeline().run()
        try damage()
        let before = server.fetches.value, build = pipeline()
        await build.run()
        XCTAssertNil(build.snapshot().failure)
        XCTAssertGreaterThan(server.fetches.value, before)
        XCTAssertEqual(try Data(contentsOf: cachedExtract), server.body.withLock { $0 })
        XCTAssertFalse(FileTools.exists(suspect))
        XCTAssertTrue(said(build, "was damaged on disk"))
    }

    /// Without a checksum it may still be whole.
    func testABadExtractStaysWhereNoOtherCanBeHad() async throws {
        await pipeline().run()
        try damage()
        let bad = try Data(contentsOf: cachedExtract), build = pipeline()
        server.failing.withLock { $0 = true }
        await build.run()
        XCTAssertNotNil(build.snapshot().failure)
        XCTAssertEqual(try Data(contentsOf: cachedExtract), bad)
        XCTAssertNil(CacheStamp.read(besides: cachedExtract)?.lastModified, "the next build checks it")
        XCTAssertFalse(FileTools.exists(suspect))
    }

    func testWhatADownloadLeftLongAgoIsCleared() async throws {
        let part = Paths.pbfCache.appendingPathComponent("gone.osm.pbf.new.part0")
        Folders.ensure(Paths.pbfCache)
        try FileTools.write(Data(count: 10), to: part)
        try FileDates.setModified(part, to: Date().addingTimeInterval(-60 * 86_400))
        defer { FileTools.removeIfPresent(part) }
        await pipeline().run()
        XCTAssertFalse(FileTools.exists(part))
    }

    /// The card file is done by then, the BaseCamp folder is not.
    func testEachOutputHasAShareOfTheBar() async throws {
        // Long enough to be observed.
        try mkgmap.on(.card, "cp \"$D/map.img\" \"$OUT/gmapsupp.img\"; sleep 1.2; exit 0")
        try mkgmap.on(.gmap, "touch \"$D/started\"; sleep 0.3")
        let build = pipeline { $0.format = .both }, started = mkgmap.folder.appendingPathComponent("started")
        let run = Task { await build.run() }
        try await eventually("mkgmap") { FileTools.exists(started) }
        let bar = build.context.board.stages.first { $0.id == .compile }?.fraction ?? 1
        _ = try await settled(run, "the build")
        XCTAssertGreaterThan(bar, 0)
        XCTAssertLessThan(bar, 0.999)
        XCTAssertNil(build.snapshot().failure)
    }

    private func said(_ build: BuildPipeline, _ words: String) -> Bool {
        build.log.snapshot().contains { $0.text.contains(words) }
    }

    private func damage() throws {
        var bytes = try Data(contentsOf: cachedExtract)
        bytes.replaceSubrange(bytes.count / 2..<bytes.count / 2 + 40, with: Data(count: 40))
        let stamp = CacheStamp.read(besides: cachedExtract)
        try FileTools.write(bytes, to: cachedExtract)
        stamp?.write(besides: cachedExtract)
    }
}
#endif
