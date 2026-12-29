import XCTest

@testable import kmap

final class ElevationStageTests: ReliefTestCase {
    /// The road repair reads the elevation cache.
    func testAMapWithNoReliefSkipsBothHalvesAndOpensTheTerrain() async throws {
        try plant("COP1", ["N44E034"])
        var recipe = context().recipe
        recipe.contours = false
        recipe.demLayer = false
        let build = PipelineFixture.context(recipe), terrain = Gate<[URL]>()
        let files = try await stage(build, terrain).run([])
        XCTAssertEqual(files, [])
        XCTAssertEqual(build.board.status(of: .elevation), .skipped)
        XCTAssertEqual(build.board.status(of: .elevationBuild), .skipped)
        XCTAssertEqual(terrain.opened?.map(\.lastPathComponent), ["COP1"])
    }

    /// Otherwise a repair waiting for the tiles never ends.
    func testAFailureOpensTheTerrainToo() async {
        var recipe = context().recipe
        recipe.region = Region(id: "x", name: "X", parentID: nil, pbfURL: nil, bbox: .empty, boxes: [])
        recipe.contours = true
        let build = PipelineFixture.context(recipe), terrain = Gate<[URL]>()
        do {
            _ = try await stage(build, terrain).run([])
            XCTFail("elevation for no ground")
        } catch {
            guard case BuildError.noBoundingBox = error else { return XCTFail("\(error)") }
        }
        XCTAssertNotNil(terrain.opened)
    }

    func testACachedMapIsContouredWithNoNetwork() async throws {
        for cell in ["N44E034", "N44E035", "N45E034", "N45E035"] {
            try plant("COP1", cell, side: 21) { row, column in Int16(row * 5 + column) }
        }
        try outline([(34.2, 44.2), (35.6, 44.2), (35.6, 45.6), (34.2, 45.6)])
        var recipe = context(workRoot: try scratchFolder()).recipe
        recipe.contours = true
        recipe.demLayer = false
        let build = PipelineFixture.context(recipe)
        let files = try await stage(build, Gate()).run([])
        XCTAssertEqual(
            files.map(\.lastPathComponent),
            (0..<4).map { "contour000\($0).osm.pbf" }
        )
        XCTAssertEqual(build.board.status(of: .elevation), .skipped, "nothing was fetched")
        XCTAssertEqual(build.board.status(of: .elevationBuild), .done)
    }

    func testCachedTilesForTheLayerAloneAreNoWork() async throws {
        try wholeGround { _, _ in 100 }
        let build = try build { $0.demLayer = true }
        _ = try await stage(build, Gate()).run([])
        XCTAssertEqual(build.board.status(of: .elevation), .skipped)
        XCTAssertEqual(build.board.status(of: .elevationBuild), .skipped)
    }

    func testALayerWithNoTilesFailsTheBuild() async throws {
        let build = try build("") { $0.demLayer = true }
        do {
            _ = try await stage(build, Gate()).run([])
            XCTFail("a layer of nothing")
        } catch {
            guard case BuildError.noElevationTiles = error else { return XCTFail("\(error)") }
        }
    }

    func testLevelGroundIsBuiltWithoutContours() async throws {
        try wholeGround { _, _ in 100 }
        let build = try build { $0.contours = true }
        let files = try await stage(build, Gate()).run([])
        XCTAssertEqual(files, [])
        XCTAssertEqual(build.board.status(of: .elevationBuild), .done)
    }

    #if !os(Windows)
    func testGroundThatDoesNotReadFailsTheBuild() async throws {
        try XCTSkipIf(getuid() == 0, "rights do not stop root")
        try wholeGround { _, _ in 100 }
        for tile in FolderListing.contents(of: Paths.hgtCache.appendingPathComponent("COP1")) {
            try FileManager.default.setAttributes([.posixPermissions: 0], ofItemAtPath: tile.path)
        }
        let build = try build { $0.contours = true }
        do {
            _ = try await stage(build, Gate()).run([])
            XCTFail("no contours, and no failure")
        } catch {
            guard case BuildError.noContours = error else { return XCTFail("\(error)") }
        }
    }
    #endif

    /// An earlier run of the build may have checked before they came.
    func testTilesThatLandedAreFoundAgain() async throws {
        let build = try build { $0.demLayer = true }, relief = Relief(build), terrain = Gate<[URL]>()
        XCTAssertEqual(relief.store.searchPaths(), [])
        try wholeGround { _, _ in 100 }
        _ = try await ElevationStage(context: build, relief: relief, lists: DEMTileLists(), terrain: terrain).run([])
        XCTAssertEqual(terrain.opened?.map(\.lastPathComponent), ["COP1"])
    }

    /// A raised summit would trace as a ring.
    func testTheContoursAreOfTheGroundBeforeTheSummitsAreRaised() async throws {
        try wholeGround { row, column in Int16(1000 + abs(row - 10) + abs(column - 10)) }
        let extract = try scratchFolder().appendingPathComponent("in.osm.pbf"), writer = try PBFWriter(to: extract)
        writer.header()
        writer.nodes([PBFNode(id: 1, lat: 44.5, lon: 34.5, tags: [("natural", "peak"), ("ele", "1055")])])
        try writer.finish()
        var made: [[String]] = []
        for fixes in [false, true] {
            let build = try build {
                $0.contours = true
                $0.contourInterval = 5
                $0.demLayer = true
                $0.fixSummits = fixes
            }
            let relief = Relief(build)
            let files = try await ElevationStage(
                context: build,
                relief: relief,
                lists: DEMTileLists(),
                terrain: Gate()
            ).run([extract])
            let first = try XCTUnwrap(files.first)
            made.append(try TagReader.read(first).ways.values.compactMap { $0["ele"] }.sorted())
            XCTAssertEqual(relief.store.folder(of: cell(44, 34))?.path.contains("hgt-peaks"), fixes)
        }
        XCTAssertFalse(made[0].isEmpty)
        XCTAssertEqual(made[0], made[1])
    }

    /// After a new download of a damaged extract the raised copies would trace rings.
    func testARunAgainStartsFromTheCacheNotFromTheCopiesOfTheLast() async throws {
        try wholeGround { _, _ in 100 }
        let build = try build { $0.demLayer = true }, relief = Relief(build), terrain = Gate<[URL]>()
        let stale = build.recipe.workDirectory.appendingPathComponent("hgt-peaks/COP1", isDirectory: true)
        Folders.ensure(stale)
        relief.store.burned([cell(44, 34): stale])
        _ = try await ElevationStage(context: build, relief: relief, lists: DEMTileLists(), terrain: terrain).run([])
        XCTAssertEqual(terrain.opened?.map(\.lastPathComponent), ["COP1"])
        XCTAssertFalse(terrain.opened?.contains(stale) ?? true)
        XCTAssertFalse(FileTools.exists(stale))
    }

    private func stage(_ build: BuildContext, _ terrain: Gate<[URL]>) -> ElevationStage {
        ElevationStage(context: build, relief: Relief(build), lists: DEMTileLists(), terrain: terrain)
    }

    private func build(_ sources: String = "copernicus1", _ change: (inout BuildRecipe) -> Void) throws -> BuildContext
    {
        var recipe = context(sources, workRoot: try scratchFolder()).recipe
        recipe.contours = false
        recipe.demLayer = false
        recipe.fixSummits = false
        change(&recipe)
        return PipelineFixture.context(recipe)
    }

    private func wholeGround(_ height: (Int, Int) -> Int16) throws {
        for cell in ["N44E034", "N44E035", "N45E034", "N45E035"] { try plant("COP1", cell, side: 21, height) }
        try outline([(34.2, 44.2), (35.6, 44.2), (35.6, 45.6), (34.2, 45.6)])
    }
}
