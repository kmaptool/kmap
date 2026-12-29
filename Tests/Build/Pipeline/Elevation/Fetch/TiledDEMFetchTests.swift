import XCTest

@testable import kmap

final class TiledDEMFetchTests: ReliefTestCase {
    func testASourceWithNothingLeftSpeaksOnlyInTheDetailedLog() throws {
        try plant("COP1", ["N44E034", "N44E035", "N45E034", "N45E035"])
        let build = context("copernicus1,fabdem1", log: Log(showing: .debug))
        try fetch(FABDEM.v12, build)
        let said = build.log.snapshot()
        XCTAssertEqual(said.filter { $0.text.hasPrefix("nothing left") }.map(\.severity), [.debug])
        XCTAssertEqual(said.filter { $0.severity > .debug }.map(\.text), [])
    }

    /// Kept, it would fail every later build.
    func testATileThatWillNotReadIsLetGoToBeFetchedAgain() throws {
        let copernicus = CopernicusDEM.glo30, build = context()
        let files = try unreadable(copernicus)
        try fetch(copernicus, build)
        XCTAssertEqual(files.filter(FileTools.exists), [])
        let said = build.log.snapshot().map(\.text)
        XCTAssertTrue(said.contains { $0.contains("fetched again on the next build") }, "\(said)")
    }

    /// The source has no such format, so the header is damaged.
    func testATileOfAFormatNotReadIsFetchedAgain() throws {
        let copernicus = CopernicusDEM.glo30, files = try unreadable(copernicus)
        for file in files { try FileTools.write(Data([0x49, 0x49, 43, 0, 8, 0, 0, 0]) + Data(count: 100), to: file) }
        try fetch(copernicus, context())
        XCTAssertEqual(files.filter(FileTools.exists), [])
    }

    /// Whole, but of another place.
    func testATileOfAnotherCellIsFetchedAgain() throws {
        let copernicus = CopernicusDEM.glo30, files = try unreadable(copernicus)
        let raster = try TIFFBuilder.wholeCell(cell(10, 10), of: 0x43)
        for file in files { try FileTools.write(raster, to: file) }
        try fetch(copernicus, context())
        XCTAssertEqual(files.filter(FileTools.exists), [])
        XCTAssertEqual(FolderListing.contents(of: copernicus.cacheDirectory, extension: "hgt"), [])
    }

    /// It opens, and 1 of its strips does not unpack.
    func testATileDamagedInsideIsLetGoAndTheOthersAreConverted() throws {
        let copernicus = CopernicusDEM.glo30, build = context(), damaged = cell(44, 34)
        let files = try unreadable(copernicus)
        for file in files { FileTools.removeIfPresent(file) }
        for (cell, broken) in [(damaged, 2), (cell(44, 35), nil), (cell(45, 34), nil), (cell(45, 35), nil)] {
            let raster = try TIFFBuilder.wholeCell(cell, of: 0x43, broken: broken)
            try FileTools.write(raster, to: copernicus.downloadedTif(cell))
        }
        try fetch(copernicus, build, last: true)
        XCTAssertEqual(files.filter(FileTools.exists), [])
        XCTAssertEqual(
            FolderListing.contents(of: copernicus.cacheDirectory, extension: "hgt").map(\.lastPathComponent).sorted(),
            ["N44E035.hgt", "N45E034.hgt", "N45E035.hgt"]
        )
    }

    /// It reads, but has no heights. A new download would be the same.
    func testACellThatFailedKeepsADownloadThatReads() throws {
        let copernicus = CopernicusDEM.glo30, build = context(), empty = cell(44, 35)
        let files = try unreadable(copernicus)
        for file in files { FileTools.removeIfPresent(file) }
        for cell in [empty, cell(44, 34), cell(45, 34), cell(45, 35)] {
            let raster = try TIFFBuilder.wholeCell(cell, of: cell == empty ? 0xFF : 0x43)
            try FileTools.write(raster, to: copernicus.downloadedTif(cell))
        }
        let unreached = try fetch(copernicus, build)
        XCTAssertEqual(unreached.map(\.cells), [[empty]])
        XCTAssertNil(unreached.first?.trouble)
        XCTAssertEqual(files.filter(FileTools.exists), [copernicus.downloadedTif(empty)])
        XCTAssertTrue(build.log.snapshot().contains { $0.text.contains("no elevation data covering N44E035") })
    }

    /// A build stopped between a conversion and the end left it.
    func testTheDownloadOfAConvertedCellIsLetGo() throws {
        let copernicus = CopernicusDEM.glo30, build = context()
        let files = try unreadable(copernicus)
        try plant("COP1", ["N44E034", "N44E035", "N45E034", "N45E035"])
        try fetch(copernicus, build)
        XCTAssertEqual(files.filter(FileTools.exists), [])
    }

    /// As left by older versions of kmap, and with no network.
    func testEdgesThatDifferInTheCacheAreMadeToAgree() throws {
        try plant("COP3", "N44E034", side: 1201) { _, column in column == 1200 ? 0 : 100 }
        for name in ["N44E035", "N45E034", "N45E035"] { try plant("COP3", name, side: 1201) { _, _ in 200 } }
        let build = context("copernicus3"), source = CopernicusDEM.glo90
        try fetch(source, build)
        let tile = try XCTUnwrap(HGTTile(source.cachedTile(cell(44, 34)), source.grid))
        XCTAssertEqual([1199, 1200].map { UInt16(bigEndian: tile.sample(5 * 1201 + $0)) }, [100, 200])
        XCTAssertTrue(build.log.snapshot().contains { $0.text.contains("shared edges matched") })
        let again = context("copernicus3")
        try fetch(source, again)
        XCTAssertFalse(again.log.snapshot().contains { $0.text.contains("shared edges matched") })
    }

    /// Otherwise each build reads the edges of every tile.
    func testTilesThatAgreeAreRecorded() throws {
        let names = ["N44E034", "N44E035", "N45E034", "N45E035"], source = CopernicusDEM.glo90
        for name in names {
            try plant("COP3", name, side: 1201) { _, _ in 200 }
            let tile = source.cacheDirectory.appendingPathComponent(name + ".hgt")
            try FileDates.setModified(tile, to: Date().addingTimeInterval(-3600))
        }
        let cells = [cell(44, 34), cell(44, 35), cell(45, 34), cell(45, 35)]
        var before = HGTSeamRecord(in: source.cacheDirectory)
        XCTAssertEqual(Set(before.unknown(cells).keys), Set(cells))
        try fetch(source, context("copernicus3"))
        var after = HGTSeamRecord(in: source.cacheDirectory)
        XCTAssertEqual(after.unknown(cells).count, 0)
    }

    #if canImport(Darwin)
    /// As settled, it would keep its edges for good.
    func testATileThatCannotBeWrittenIsTriedAgain() throws {
        try plant("COP3", "N44E034", side: 1201) { _, column in column == 1200 ? 0 : 100 }
        for name in ["N44E035", "N45E034", "N45E035"] { try plant("COP3", name, side: 1201) { _, _ in 200 } }
        let source = CopernicusDEM.glo90, tile = source.cachedTile(cell(44, 34)).path
        defer { try? FileManager.default.setAttributes([.immutable: false], ofItemAtPath: tile) }
        let long = Date().addingTimeInterval(-3600)
        for (isHeld, said) in [(true, "could not be written"), (true, "could not be written"), (false, "matched")] {
            try FileManager.default.setAttributes([.immutable: false], ofItemAtPath: tile)
            // Tiles of seconds ago are never recorded.
            for file in FolderListing.contents(of: source.cacheDirectory, extension: "hgt") {
                try FileDates.setModified(file, to: long)
            }
            try FileManager.default.setAttributes([.immutable: isHeld], ofItemAtPath: tile)
            let build = context("copernicus3")
            try fetch(source, build)
            XCTAssertTrue(build.log.snapshot().contains { $0.text.contains(said) }, said)
        }
    }
    #endif

    func testTheLastSourceEndsTheDownload() throws {
        let copernicus = CopernicusDEM.glo30
        _ = try unreadable(copernicus)
        try plant("VIEW1", ["N44E034"])
        for last in [false, true] {
            let build = context()
            build.board.set(.elevation, .running)
            if !last { _ = try unreadable(copernicus) }
            try fetch(copernicus, build, last: last)
            XCTAssertEqual(build.board.status(of: .elevation) == .running, !last)
            _ = try unreadable(copernicus)
        }
    }

    #if !os(Windows)
    /// The stage that fails is the download, though a tile came and is converted.
    func testADownloadWithTilesToComeIsNotFinished() async throws {
        for status in [403, 501] { try await fetchWithoutAnswer(status) }
    }

    private func fetchWithoutAnswer(_ status: Int) async throws {
        let server = try LoopbackServer { _ in .init(status: status, headers: [("Content-Length", "0")]) }
        defer { server.stop() }
        let source = TifTestSource(server: server), build = context()
        Folders.ensure(source.tifCacheDirectory)
        addTeardownBlock {
            for folder in [source.tifCacheDirectory, source.cacheDirectory] { FileTools.removeIfPresent(folder) }
        }
        let kept = cell(44, 34)
        try FileTools.write(try TIFFBuilder.wholeCell(kept, of: 0x43), to: source.downloadedTif(kept))
        build.board.set(.elevation, .running)
        let unreached = try await run(source, build)
        XCTAssertEqual(unreached.map(\.cells.count), [3])
        XCTAssertEqual(unreached.map(\.isCutShort), [status == 501], "403 is of the file")
        XCTAssertTrue(source.has(kept))
        XCTAssertEqual(build.board.status(of: .elevation), .running)
    }

    /// It did not read there. The last tile comes after that.
    func testADownloadThatAnotherKmapTookAwayIsNamed() async throws {
        let kept = cell(44, 34), late = "/N45E035.tif", fetched = Locked<URL?>(nil)
        let raster = try TIFFBuilder.wholeCell(cell(45, 35), of: 0x43)
        let server = try LoopbackServer { request in
            guard request.path == late else { return .init(status: 404, headers: [("Content-Length", "0")]) }
            if let file = fetched.withLock({ $0 }) { FileTools.removeIfPresent(file) }
            return .serving(raster, to: request)
        }
        defer { server.stop() }
        let source = TifTestSource(server: server), build = context()
        Folders.ensure(source.tifCacheDirectory)
        addTeardownBlock {
            for folder in [source.tifCacheDirectory, source.cacheDirectory] { FileTools.removeIfPresent(folder) }
        }
        try FileTools.write(Data("not a tiff".utf8), to: source.downloadedTif(kept))
        fetched.withLock { $0 = source.downloadedTif(kept) }
        let unreached = try await run(source, build)
        XCTAssertEqual(unreached.map(\.cells), [[cell(44, 35), cell(45, 34)], [kept]])
        XCTAssertEqual(unreached.map { $0.trouble is DownloadTakenAway }, [false, true])
        XCTAssertFalse(unreached.contains { $0.isCutShort })
        XCTAssertTrue(source.has(cell(45, 35)))
    }

    /// The tile is there, and the download is gone.
    func testATileThatAnotherKmapConvertedIsNoTrouble() async throws {
        let shared = cell(44, 34), made = Locked<(tif: URL, tile: URL)?>(nil)
        let server = try LoopbackServer { _ in
            if let (tif, tile) = made.withLock({ $0 }), FileTools.exists(tif) {
                _ = try? HGTFixture.constant(100, at: tile)
                FileTools.removeIfPresent(tif)
            }
            return .init(status: 404, headers: [("Content-Length", "0")])
        }
        defer { server.stop() }
        let source = TifTestSource(server: server), build = context(), tif = source.downloadedTif(shared)
        for folder in [source.tifCacheDirectory, source.cacheDirectory] {
            Folders.ensure(folder)
            addTeardownBlock { FileTools.removeIfPresent(folder) }
        }
        try FileTools.write(Data("not a tiff".utf8), to: tif)
        made.withLock { $0 = (tif, source.cachedTile(shared)) }
        let unreached = try await run(source, build)
        XCTAssertTrue(source.has(shared))
        XCTAssertEqual(unreached.map(\.cells), [[cell(44, 35), cell(45, 34), cell(45, 35)]])
    }

    private func run(_ source: TifTestSource, _ build: BuildContext) async throws -> [UnreachedCells] {
        let relief = Relief(build)
        return try await TiledDEMFetch(
            context: build,
            relief: relief,
            progress: ElevationProgress(context: build, relief: relief, extractBytes: 0),
            lists: DEMTileLists { _ in nil },
            source: source
        )
        .run(FetchStep(index: 0, endsDownloads: true, report: .silent))
    }
    #endif

    /// Kept from a build that was stopped.
    func testDownloadsAlreadyHereAreNoDownload() throws {
        let copernicus = CopernicusDEM.glo30, build = context()
        _ = try unreadable(copernicus)
        build.board.set(.elevation, .running)
        try fetch(copernicus, build, last: true)
        XCTAssertEqual(build.board.status(of: .elevation), .skipped)
    }

    @discardableResult
    private func fetch(
        _ source: any DEMTileSource,
        _ build: BuildContext,
        last: Bool = false
    ) throws -> [UnreachedCells] {
        func run(_ source: some DEMTileSource) throws -> [UnreachedCells] {
            try fetch(each: source, build, last: last)
        }
        return try run(source)
    }

    private func fetch(each source: some DEMTileSource, _ build: BuildContext, last: Bool) throws -> [UnreachedCells] {
        let relief = Relief(build)
        let progress = ElevationProgress(context: build, relief: relief, extractBytes: 0)
        return try blocking {
            try await TiledDEMFetch(
                context: build,
                relief: relief,
                progress: progress,
                lists: DEMTileLists(),
                source: source
            )
            .run(FetchStep(index: 0, endsDownloads: last, report: .silent))
        }
    }

    private func unreadable(_ source: any DEMTileSource) throws -> [URL] {
        Folders.ensure(source.tifCacheDirectory)
        addTeardownBlock { FileTools.removeIfPresent(source.tifCacheDirectory) }
        let files = cells("N44E034", "N44E035", "N45E034", "N45E035").map(source.downloadedTif)
        for file in files { try FileTools.write(Data("not a tiff".utf8), to: file) }
        return files
    }
}
