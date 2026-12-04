import XCTest

@testable import kmap

/// A cell staged outside the coverage would be shaded into the map.
final class DEMStagingTests: XCTestCase {
    private var pipeline: BuildPipeline!

    @MainActor
    override func setUp() async throws {
        let region = Region(
            id: "test/here",
            name: "Here",
            parentID: nil,
            pbfURL: nil,
            bbox: BBox(minLon: 34.2, minLat: 44.2, maxLon: 35.6, maxLat: 45.6),
            boxes: [BBox(minLon: 34.2, minLat: 44.2, maxLon: 35.6, maxLat: 45.6)]
        )
        let style = MapStyle(
            id: "plain",
            name: "Plain",
            summary: "",
            origin: .builtin,
            styleDirectory: nil,
            typURL: nil,
            familyID: 6300,
            productID: 1
        )
        var recipe = BuildRecipe(
            region: region,
            style: style,
            outputDirectory: URL(fileURLWithPath: NSTemporaryDirectory())
        )
        recipe.demSources = "copernicus1"
        let settings = SettingsStore()
        let toolchain = Toolchain(settings: settings)
        pipeline = BuildPipeline(
            recipe: recipe,
            settings: settings,
            toolchain: toolchain
        )
    }

    private func plant(_ source: String, _ cells: [String]) throws {
        let dir = Paths.hgtCache.appendingPathComponent(source, isDirectory: true)
        Paths.ensure(dir)
        for cell in cells {
            try FileTools.write(Data(source.utf8), to: dir.appendingPathComponent(cell + ".hgt"))
        }
    }

    override func tearDown() async throws {
        try? FileManager.default.removeItem(at: Paths.hgtCache)
    }

    func testTheSourcesUsedAreTheOnesTheCellsCameFrom() throws {
        try plant("COP1", ["N44E034", "N44E035", "N45E034"])
        try plant("VIEW3", ["N44E034", "N45E035", "N50E040"])
        try plant("GED1", ["N50E040"])
        XCTAssertEqual(pipeline.demSourcesUsed(), ["copernicus1", "view3"])
    }

    func testNoCellsMeansNoSourcesUsed() {
        XCTAssertEqual(pipeline.demSourcesUsed(), [])
    }

    func testOnlyCoverageCellsAreStaged() throws {
        try plant("COP1", ["N44E034", "N44E035", "N45E034"])
        try plant("VIEW3", ["N44E034", "N45E035", "N50E040"])

        let staged = pipeline.stageDEMCells()
        let dir = try XCTUnwrap(staged.first)
        let names = try FileManager.default.contentsOfDirectory(atPath: dir.path).sorted()

        XCTAssertEqual(names, ["N44E034.hgt", "N44E035.hgt", "N45E034.hgt", "N45E035.hgt"])

        // A link, or a copy where links are refused.
        func source(_ name: String) throws -> String {
            try String(contentsOf: dir.appendingPathComponent(name), encoding: .utf8)
        }
        XCTAssertEqual(try source("N44E034.hgt"), "COP1")
        XCTAssertEqual(try source("N45E035.hgt"), "VIEW3")
    }

    func testTheLikeProviderFillsTheHoleFirst() throws {
        try plant("COP3", ["N44E034"])
        try plant("VIEW1", ["N44E035"])
        try plant("VIEW3", ["N44E035"])

        var recipe = pipeline.recipe
        recipe.demSources = "copernicus3"
        let settings = SettingsStore()
        let toolchain = Toolchain(settings: settings)
        let chose3 = BuildPipeline(
            recipe: recipe,
            settings: settings,
            toolchain: toolchain
        )
        let dir = try XCTUnwrap(chose3.stageDEMCells().first)
        XCTAssertEqual(
            try String(contentsOf: dir.appendingPathComponent("N44E035.hgt"), encoding: .utf8),
            "VIEW3"
        )
    }

    func testASourceWithNothingLeftSpeaksOnlyInTheDetailedLog() throws {
        try plant("COP1", ["N44E034", "N44E035", "N45E034", "N45E035"])
        var recipe = pipeline.recipe
        recipe.demSources = "copernicus1,fabdem1"
        let settings = SettingsStore()
        let toolchain = Toolchain(settings: settings)
        let chained = BuildPipeline(
            recipe: recipe,
            settings: settings,
            toolchain: toolchain,
            showing: .debug
        )
        let fabdem = try XCTUnwrap(DEMSources.tiled("fabdem1"))
        let bbox = recipe.region.bbox
        try blocking { try await chained.fetchDEMTiles(fabdem, covering: bbox, last: false) }

        let said = chained.log.snapshot()
        XCTAssertEqual(said.filter { $0.text.hasPrefix("nothing left") }.map(\.severity), [.debug])
        XCTAssertEqual(said.filter { $0.severity > .debug }.map(\.text), [])
    }

    /// Kept, it would fail every later build.
    func testATileThatWillNotReadIsLetGoToBeFetchedAgain() throws {
        let copernicus = try XCTUnwrap(DEMSources.tiled("copernicus1"))
        Paths.ensure(copernicus.tifCacheDirectory)
        let cells = [(44, 34), (44, 35), (45, 34), (45, 35)]
        for (lat, lon) in cells {
            try FileTools.write(Data("not a tiff".utf8), to: copernicus.downloadedTif(lat: lat, lon: lon))
        }
        defer { FileTools.removeIfPresent(copernicus.tifCacheDirectory) }
        let bbox = pipeline.recipe.region.bbox
        try blocking { try await self.pipeline.fetchDEMTiles(copernicus, covering: bbox, last: false) }

        for (lat, lon) in cells {
            XCTAssertFalse(FileTools.exists(copernicus.downloadedTif(lat: lat, lon: lon)))
        }
        let said = pipeline.log.snapshot().map(\.text)
        XCTAssertTrue(said.contains { $0.contains("fetched again on the next build") }, "\(said)")
    }

    /// Another kmap converted the cell and removed the download meanwhile.
    func testACellAnotherKmapConvertedMeanwhileIsKept() throws {
        let copernicus = try XCTUnwrap(DEMSources.tiled("copernicus1"))
        Paths.ensure(copernicus.tifCacheDirectory)
        defer { FileTools.removeIfPresent(copernicus.tifCacheDirectory) }
        let hgt = copernicus.cachedTile(lat: 44, lon: 34)
        Paths.ensure(hgt.deletingLastPathComponent())
        try FileTools.write(Data("theirs".utf8), to: hgt)
        let mosaic = HGTConversion.Mosaic { lat, lon in
            let file = copernicus.downloadedTif(lat: lat, lon: lon)
            return FileTools.exists(file) ? file : nil
        }

        XCTAssertNoThrow(try pipeline.convertDEMTile((lat: 44, lon: 34), from: mosaic, flavor: copernicus))
        XCTAssertEqual(try Data(contentsOf: hgt), Data("theirs".utf8))
    }

    /// Not the finest folder the shared cache holds.
    func testTheArcSecondsFollowTheMapsOwnCells() throws {
        var recipe = pipeline.recipe
        recipe.demSources = "copernicus1,copernicus3"
        let settings = SettingsStore()
        let toolchain = Toolchain(settings: settings)
        let chained = BuildPipeline(
            recipe: recipe,
            settings: settings,
            toolchain: toolchain
        )
        try plant("COP1", ["N10E010"])
        try plant("COP3", ["N44E034", "N44E035", "N45E034", "N45E035"])
        XCTAssertFalse(chained.hasOneArcSecondData, "every cell is 3 arc-seconds")
        try plant("COP1", ["N44E034", "N44E035", "N45E034"])
        chained.forgetDEMSearchPaths()
        XCTAssertTrue(chained.hasOneArcSecondData, "most cells are 1 arc-second")
    }

    func testEachFetchWeighsTheCellsItWillFetch() async throws {
        var recipe = pipeline.recipe
        recipe.demSources = "copernicus1,copernicus3"
        let settings = SettingsStore()
        let toolchain = Toolchain(settings: settings)
        let chained = BuildPipeline(
            recipe: recipe,
            settings: settings,
            toolchain: toolchain
        )
        let coverage = ElevationCost.tileCoverage
        defer { ElevationCost.tileCoverage = coverage }
        ElevationCost.tileCoverage = { flavor in
            flavor.sourceID == "copernicus1"
                ? ["N44E034", "N44E035", "N45E034"] : ["N44E034", "N44E035", "N45E034", "N45E035"]
        }
        try plant("COP1", ["N44E034"])
        let weights = await chained.fetchWeights(chained.fetchSteps)
        XCTAssertEqual(weights, [2, 1])
    }

    func testACachedBuildAsksForNoTileList() async throws {
        var recipe = pipeline.recipe
        recipe.demSources = "copernicus1,copernicus3"
        let settings = SettingsStore()
        let toolchain = Toolchain(settings: settings)
        let chained = BuildPipeline(
            recipe: recipe,
            settings: settings,
            toolchain: toolchain
        )
        let coverage = ElevationCost.tileCoverage
        defer { ElevationCost.tileCoverage = coverage }
        let asked = Locked(0)
        ElevationCost.tileCoverage = { _ in
            asked.withLock { $0 += 1 }
            return []
        }
        try plant("COP1", ["N44E034", "N44E035", "N45E034", "N45E035"])
        let weights = await chained.fetchWeights(chained.fetchSteps)
        XCTAssertEqual(weights, [0, 0])
        XCTAssertEqual(asked.withLock { $0 }, 0)
    }

    func testATileListIsAskedOnceABuild() async throws {
        var recipe = pipeline.recipe
        recipe.demSources = "copernicus1,copernicus3"
        let settings = SettingsStore()
        let toolchain = Toolchain(settings: settings)
        let chained = BuildPipeline(
            recipe: recipe,
            settings: settings,
            toolchain: toolchain
        )
        let coverage = ElevationCost.tileCoverage
        defer { ElevationCost.tileCoverage = coverage }
        let asked = Locked(0)
        ElevationCost.tileCoverage = { _ in
            asked.withLock { $0 += 1 }
            return nil
        }
        _ = await chained.fetchWeights(chained.fetchSteps)
        _ = await chained.fetchWeights(chained.fetchSteps)
        XCTAssertEqual(asked.withLock { $0 }, 1)
    }

    func testARetiredSourcesFolderFillsNothing() throws {
        try plant("COP1", ["N44E034"])
        try plant("SRTM1", ["N44E035"])
        try plant("ALOS1", ["N45E034"])
        let dir = try XCTUnwrap(pipeline.stageDEMCells().first)
        XCTAssertTrue(FileTools.exists(dir.appendingPathComponent("N44E034.hgt")))
        XCTAssertFalse(FileTools.exists(dir.appendingPathComponent("N44E035.hgt")))
        XCTAssertFalse(FileTools.exists(dir.appendingPathComponent("N45E034.hgt")))
    }

    func testACreditedSourceTheMapDoesNotNameFillsNothing() throws {
        // FABDEM's licence asks for credit.
        try plant("COP1", ["N44E034"])
        try plant("FAB1", ["N44E034", "N44E035"])
        let dir = try XCTUnwrap(pipeline.stageDEMCells().first)
        XCTAssertTrue(FileTools.exists(dir.appendingPathComponent("N44E034.hgt")))
        XCTAssertFalse(FileTools.exists(dir.appendingPathComponent("N44E035.hgt")))
    }

    func testASourceWhoseCreditTheMapCarriesMayFillIt() {
        // FABDEM's credit has that of Copernicus in it.
        XCTAssertEqual(BuildPipeline.uncreditedDirectories(chosen: ["fabdem1"]), ["ged1"])
        XCTAssertEqual(BuildPipeline.uncreditedDirectories(chosen: ["copernicus1"]), ["fab1", "ged1"])
        XCTAssertEqual(
            BuildPipeline.uncreditedDirectories(chosen: ["view1", "view3"]),
            ["cop1", "cop3", "fab1", "ged1"]
        )
        XCTAssertEqual(BuildPipeline.uncreditedDirectories(chosen: ["gedtm1", "fabdem1"]), [])
    }

    func testTheFetchesFollowTheRecipesOrder() {
        func steps(_ sources: String) -> [String] {
            var recipe = pipeline.recipe
            recipe.demSources = sources
            let settings = SettingsStore()
            let toolchain = Toolchain(settings: settings)
            let built = BuildPipeline(
                recipe: recipe,
                settings: settings,
                toolchain: toolchain
            )
            return built.fetchSteps.map { step in
                switch step {
                case .direct(let source): source.sourceID
                case .viewfinder(let resolutions): "view" + resolutions.map(String.init).joined(separator: "+")
                }
            }
        }
        // A later source fills what the earlier leave.
        XCTAssertEqual(steps("view1,fabdem1"), ["view1", "fabdem1"])
        XCTAssertEqual(steps("view1,view3,copernicus1"), ["view1+3", "copernicus1"])
        XCTAssertEqual(steps("view1,gedtm1,view3"), ["view1", "gedtm1", "view3"])
        XCTAssertEqual(steps("copernicus1,copernicus3"), ["copernicus1", "copernicus3"])
    }

    func testNothingStagedMeansNoDEMOption() throws {
        XCTAssertEqual(
            pipeline.stageDEMCells(),
            [],
            "an empty cache stages nothing rather than an empty directory"
        )
    }
}
