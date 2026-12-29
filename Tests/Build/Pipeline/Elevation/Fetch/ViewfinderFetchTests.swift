import XCTest

@testable import kmap

final class ViewfinderFetchTests: ReliefTestCase {
    /// In no archive kept here.
    private let sea = "S10W140"
    private let all = ["N44E034", "N44E035", "N45E034", "N45E035"]

    #if !os(Windows)
    func testACellInNoArchiveIsNotPublished() async throws {
        let (build, unreached) = try await fetch(claimed: [sea])
        XCTAssertTrue(said(build).contains("Viewfinder: 0/4 tile(s) in the cache, 4 not published"))
        XCTAssertEqual(unreached.map(\.cells.count), [4])
        XCTAssertNil(unreached.first?.trouble)
    }

    func testAnArchiveOutOfReachIsNotSea() async throws {
        try plant("VIEW3", ["N44E035"])
        let (build, unreached) = try await fetch(claimed: ["N44E034", "N44E035"])
        XCTAssertTrue(said(build).contains("Viewfinder: 1/4 tile(s) in the cache, 2 not published"))
        XCTAssertEqual(unreached.map(\.cells), [[cell(44, 34)], [cell(45, 34), cell(45, 35)]])
        XCTAssertEqual(unreached.map { $0.trouble != nil }, [true, false])
        XCTAssertEqual(unreached.map(\.isCutShort), [false, false], "the archive is not there, and the server is")
    }

    func testACachedBuildNeedsNoIndex() async throws {
        try plant("VIEW3", all)
        let build = context("view3"), relief = Relief(build)
        let unreached = try await step(build, relief, [.threeArcSeconds]).run(once)
        XCTAssertTrue(unreached.isEmpty)
        XCTAssertFalse(FileTools.exists(ViewfinderDEM.threeArcSeconds.indexFile))
    }

    /// The finer source is down, and its index lists an archive with the cell.
    func testTheNextSourceHasTheCell() async throws {
        try plant("VIEW3", all)
        let (build, unreached) = try await fetch(claimed: all, from: [.oneArcSecond, .threeArcSeconds])
        XCTAssertTrue(unreached.isEmpty)
        XCTAssertTrue(said(build).contains("Viewfinder: 4/4 tile(s) in the cache"))
    }

    func testAStopIsNotSea() async throws {
        let run = Task { [self] in
            withUnsafeCurrentTask { $0?.cancel() }
            _ = try await fetch(claimed: all)
        }
        switch try await settled(run, "the stopped fetch") {
        case .success: XCTFail("went on after a stop")
        case .failure(let error): XCTAssertTrue(error is CancellationError, "\(error)")
        }
    }

    /// Nothing listens on the port, and the tries of an archive take 14 s.
    func testAServerThatFailsIsAskedOnce() async throws {
        let archives = Dictionary(uniqueKeysWithValues: all.map { ("http://127.0.0.1:9/\($0).zip", [$0]) })
        try index(archives, .threeArcSeconds)
        let build = context("view3"), relief = Relief(build)
        let unreached = try await step(build, relief, [.threeArcSeconds]).run(once)
        XCTAssertEqual(unreached.map(\.cells.count), [4])
        XCTAssertEqual(unreached.map(\.isCutShort), [true])
        XCTAssertEqual(said(build).filter { $0.hasPrefix("fetching ") }.count, 1)
    }

    /// Its archives are unknown, so no cell of it is sea.
    func testASourceWithoutAnIndexHasNoSea() async throws {
        try plant("VIEW3", ["N44E034"])
        let build = context("view1,view3"), relief = Relief(build)
        try index([:], .threeArcSeconds)
        let unreached = try await step(build, relief, [.oneArcSecond]).run(once)
        XCTAssertEqual(unreached.map(\.cells.count), [4])
        XCTAssertEqual(unreached.map(\.isCutShort), [true])
    }

    // MARK: Among the other sources

    /// Without a tile the build would end with no relief and report success.
    func testOnlyABuildWithoutATileFails() async throws {
        let server = try LoopbackServer { _ in .init(status: 404, headers: [("Content-Length", "0")]) }
        defer { server.stop() }
        try index([server.url("/K36.zip").absoluteString: ["N45E035"]], .threeArcSeconds)
        let failed = context("copernicus1,view3")
        do {
            _ = try await cascade(failed, Relief(failed), lists: [])
            XCTFail("no relief, and no failure")
        } catch {
            guard case ViewfinderTrouble.unreachable = error else { return XCTFail("\(error)") }
        }
        XCTAssertTrue(said(failed).contains { $0.hasPrefix("Viewfinder: 1 tile(s) not downloaded (N45E035)") })
        try plant("COP1", ["N44E034", "N44E035", "N45E034"])
        let build = try await cascade("copernicus1,view3")
        XCTAssertTrue(said(build).contains { $0.hasPrefix("Viewfinder: 1 tile(s) not downloaded (N45E035)") })
        try plant("COP3", ["N45E035"])
        let filled = try await cascade("copernicus1,view3,copernicus3")
        XCTAssertFalse(said(filled).contains { $0.contains("not downloaded") }, "\(said(filled))")
    }

    func testABuildOverTheSeaHasNoTiles() async throws {
        try index(["http://127.0.0.1:9/K36.zip": [sea]], .threeArcSeconds)
        do {
            _ = try await cascade("copernicus1,view3")
            XCTFail("no relief, and no failure")
        } catch {
            guard case BuildError.noElevationTiles = error else { return XCTFail("\(error)") }
        }
    }

    /// Only Viewfinder has a network here.
    func testASourceThatFailsLeavesItsCellsToTheOthers() async throws {
        try plant("VIEW3", all)
        for sources in ["copernicus1,view3", "gedtm1,view3"] {
            let build = try await cascade(sources, lists: nil)
            XCTAssertTrue(
                said(build).contains { $0.hasSuffix("4 cell(s) taken from the other sources") },
                "\(said(build))"
            )
            XCTAssertFalse(said(build).contains { $0.contains("not downloaded") })
        }
    }

    /// The next build continues with it.
    func testACellThatOnlyAFailedSourceMayHaveEndsTheBuild() async throws {
        try plant("COP1", ["N44E034", "N44E035", "N45E034"])
        let failed = context("copernicus1")
        do {
            _ = try await cascade(failed, Relief(failed), lists: nil)
            XCTFail("a hole in the relief, and no failure")
        } catch {
            XCTAssertTrue(error is NetworkClosed, "\(error)")
        }
        XCTAssertTrue(said(failed).contains { $0.hasSuffix("1 tile(s) missing, not obtained from any source") })
        Folders.ensure(GEDTM30.v12.cacheDirectory)
        try GEDTM30.v12.marks.leaveSea(cell(45, 35))
        _ = try await cascade("copernicus1,gedtm1", lists: nil)
    }

    /// The cell is in no list, and in the coastline data.
    func testACellOfOpenSeaDoesNotEndTheBuild() async throws {
        try plant("COP1", ["N44E034", "N44E035", "N45E034"])
        addTeardownBlock { FileTools.removeIfPresent(Paths.seaData) }
        try CoastFixture.pack(at: Paths.seaData, [:])
        let build = try await cascade("copernicus1", lists: nil)
        XCTAssertFalse(said(build).contains { $0.contains("not downloaded") }, "\(said(build))")
        XCTAssertFalse(said(build).contains { $0.contains("taken from the other") }, "\(said(build))")
        try CoastFixture.pack(at: Paths.seaData, [CoastTile(north: 65, east: 50): "land"])
        do {
            _ = try await cascade("copernicus1", lists: nil)
            XCTFail("a hole in the relief, and no failure")
        } catch {
            XCTAssertTrue(error is NetworkClosed, "\(error)")
        }
    }

    /// The list of the source leaves out a cell, of land or of sea.
    func testLandThatNoSourcePublishesIsToldOnce() async throws {
        try plant("COP1", ["N44E034", "N44E035", "N45E034"])
        let listed: Set = [cell(44, 34), cell(44, 35), cell(45, 34)]
        addTeardownBlock { FileTools.removeIfPresent(Paths.seaData) }
        func warnings(unsure: Set<DegreeCell> = []) async throws -> [String] {
            let build = context("copernicus1,copernicus3"), relief = Relief(build)
            _ = try await cascade(build, relief, lists: listed)
            XCTAssertEqual(relief.unsure.withLock { $0 }, unsure)
            return build.log.snapshot().filter { $0.severity == .warn }.map(\.text)
        }
        let unknown = try await warnings(unsure: [cell(45, 35)])
        XCTAssertEqual(unknown, [], "it may be sea")
        try CoastFixture.pack(at: Paths.seaData, [:])
        let sea = try await warnings()
        XCTAssertEqual(sea, [])
        try CoastFixture.pack(at: Paths.seaData, [CoastTile(north: 65, east: 50): "land"])
        let land = try await warnings()
        XCTAssertEqual(land.count, 1, "\(land)")
        XCTAssertTrue(land.first?.hasPrefix("1 tile(s) not published by the chosen sources (N45E035)") ?? false)
    }

    /// As with a server that is down: the next build continues with it.
    func testWithoutAnUnpackerNoCellOfTheSourceCanCome() async throws {
        Archive.forget()
        _ = Archive.remembered { nil }
        defer { Archive.forget() }
        try plant("COP1", ["N44E034"])
        try index(["http://127.0.0.1:9/K36.zip": ["N44E035", "N45E034", "N45E035"]], .threeArcSeconds)
        do {
            _ = try await cascade("copernicus1,view3")
            XCTFail("a hole in the relief, and no failure")
        } catch {
            guard case ViewfinderTrouble.noUnpacker = error else { return XCTFail("\(error)") }
        }
    }

    /// It ends at 65S, and a later build does not even read its index.
    func testLandOutsideASourceIsToldOf() async throws {
        let source = GEDTM30.v12
        addTeardownBlock { FileTools.removeIfPresent(Paths.seaData) }
        try CoastFixture.pack(at: Paths.seaData, [CoastTile(north: 65, east: 50): "land"])
        try plant("GED1", ["N44E034", "N44E035", "N45E034"])
        try source.marks.leaveOutside(cell(45, 35))
        let build = try await cascade("gedtm1")
        XCTAssertTrue(said(build).contains { $0.hasPrefix("1 tile(s) not published by the chosen sources (N45E035)") })
    }

    /// 1 source refuses the cell, the other does not publish it.
    func testACellThatIsRefusedAndNotPublishedIsToldOnce() async throws {
        let server = try LoopbackServer { _ in .init(status: 404, headers: [("Content-Length", "0")]) }
        defer { server.stop() }
        try index([server.url("/K36.zip").absoluteString: ["N45E035"]], .threeArcSeconds)
        addTeardownBlock { FileTools.removeIfPresent(Paths.seaData) }
        try plant("COP1", ["N44E034", "N44E035", "N45E034"])
        for hasCoast in [false, true] {
            if hasCoast { try CoastFixture.pack(at: Paths.seaData, [CoastTile(north: 65, east: 50): "land"]) }
            let build = context("copernicus1,view3"), relief = Relief(build)
            _ = try await cascade(build, relief, lists: [])
            let warnings = build.log.snapshot().filter { $0.text.contains("(N45E035)") }
            XCTAssertEqual(warnings.map(\.severity), [.warn], "\(warnings.map(\.text))")
            XCTAssertEqual(relief.unsure.withLock { $0 }, [])
        }
    }

    /// The message "No tiles for this map" would be false, as some are in the cache.
    func testACachedMapWithSeaIsNotSaidToHaveNoTiles() async throws {
        try plant("COP1", ["N44E034", "N44E035", "N45E034"])
        let part = try await cascade("copernicus1")
        XCTAssertFalse(said(part).contains { $0.contains("tiles for this map") }, "\(said(part))")
        try plant("VIEW3", all)
        FileTools.removeIfPresent(Paths.hgtCache.appendingPathComponent("COP1"))
        let none = try await cascade("copernicus1,view3")
        XCTAssertTrue(said(none).contains { $0.hasSuffix("tiles for this map") }, "\(said(none))")
    }

    /// 1 source has no index, the other refuses an archive.
    func testASourceThatFailsGoesBeforeAnArchiveInAnyOrder() async throws {
        let server = try LoopbackServer { _ in .init(status: 404, headers: [("Content-Length", "0")]) }
        addTeardownBlock { server.stop() }
        try index([server.url("/K36.zip").absoluteString: ["N45E035"]], .threeArcSeconds)
        try plant("COP1", ["N44E034", "N44E035", "N45E034"])
        for sources in ["copernicus1,view1,view3", "copernicus1,view3,view1"] {
            do {
                _ = try await cascade(sources)
                XCTFail("a hole in the relief, and no failure: \(sources)")
            } catch {
                guard case ViewfinderTrouble.noIndex = error else { return XCTFail("\(error)") }
            }
        }
    }

    /// Nothing is wanted of the 2nd source, or it does not publish what is.
    func testAWholeCacheThatTakesNoFolderIsEnough() async throws {
        try XCTSkipIf(getuid() == 0, "rights do not stop root")
        try plant("COP1", all)
        let folder = Paths.hgtCache.path
        try FileManager.default.setAttributes([.posixPermissions: 0o555], ofItemAtPath: folder)
        defer { try? FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: folder) }
        for sources in ["copernicus1,copernicus3", "copernicus1,gedtm1", "copernicus1,view3"] {
            _ = try await cascade(sources)
        }
        FileTools.removeIfPresent(Paths.hgtCache.appendingPathComponent("COP1/N45E035.hgt"))
        _ = try await cascade("copernicus1,copernicus3")
    }

    /// Viewfinder comes last, and has no archive of the cell.
    func testTheStageThatFailsIsTheDownload() async throws {
        try plant("COP1", ["N44E034", "N44E035", "N45E034"])
        try index(["http://127.0.0.1:9/K36.zip": [sea]], .threeArcSeconds)
        let build = context("copernicus1,view3")
        do {
            _ = try await cascade(build, Relief(build), lists: nil)
            XCTFail("a hole in the relief, and no failure")
        } catch {
            XCTAssertEqual(build.board.status(of: .elevation), .running)
        }
    }

    /// The tiles of the last source came, and those of the 1st did not.
    func testAnEarlierSourceThatFailedKeepsTheStageOpen() async throws {
        let last = CopernicusDEM.glo30, build = context("view1,copernicus1")
        addTeardownBlock {
            for folder in [last.tifCacheDirectory, last.cacheDirectory] { FileTools.removeIfPresent(folder) }
        }
        try Folders.make(last.tifCacheDirectory)
        try FileTools.write(try TIFFBuilder.wholeCell(cell(44, 34), of: 0x43), to: last.downloadedTif(cell(44, 34)))
        do {
            _ = try await cascade(build, Relief(build), lists: [])
            XCTFail("a hole in the relief, and no failure")
        } catch {
            XCTAssertTrue(last.has(cell(44, 34)))
            XCTAssertEqual(build.board.status(of: .elevation), .running)
        }
    }

    /// Only the server of Viewfinder gets requests.
    /// - Parameter lists: of every source with a list; nil where it is not available.
    private func cascade(_ sources: String, lists: Set<DegreeCell>? = []) async throws -> BuildContext {
        let build = context(sources)
        return try await cascade(build, Relief(build), lists: lists)
    }

    private func cascade(
        _ build: BuildContext,
        _ relief: Relief,
        lists: Set<DegreeCell>?
    ) async throws -> BuildContext {
        build.board.set(.elevation, .running)
        try await ElevationFetch(
            context: build,
            relief: relief,
            progress: ElevationProgress(context: build, relief: relief, extractBytes: 0),
            lists: DEMTileLists { _ in lists }
        )
        .run()
        return build
    }

    private func fetch(
        claimed cells: [String],
        from sources: [ViewfinderDEM] = [.threeArcSeconds]
    ) async throws -> (BuildContext, [UnreachedCells]) {
        let server = try LoopbackServer { _ in .init(status: 404, headers: [("Content-Length", "0")]) }
        defer { server.stop() }
        for source in sources { try index([server.url("/K36.zip").absoluteString: cells], source) }
        let build = context(sources.map(\.sourceID).joined(separator: ",")), relief = Relief(build)
        build.board.set(.elevation, .running)
        return (build, try await step(build, relief, sources).run(once))
    }

    private let once = FetchStep(index: 0, endsDownloads: true, report: .silent)

    private func step(_ build: BuildContext, _ relief: Relief, _ sources: [ViewfinderDEM]) -> ViewfinderFetch {
        ViewfinderFetch(
            context: build,
            relief: relief,
            progress: ElevationProgress(context: build, relief: relief, extractBytes: 0),
            first: sources[0],
            others: Array(sources.dropFirst())
        )
    }

    private func index(_ entries: [String: [String]], _ source: ViewfinderDEM) throws {
        Folders.ensure(Paths.hgtCache)
        try ViewfinderIndex(entries: entries).save(for: source)
    }

    private func said(_ build: BuildContext) -> [String] { build.log.snapshot().map(\.text) }
    #endif
}
