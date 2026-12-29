import XCTest

@testable import kmap

final class FetchWeightsTests: ReliefTestCase {
    func testEachFetchWeighsTheCellsItWillFetch() async throws {
        let build = context("copernicus1,copernicus3"), relief = Relief(build)
        let all = Set(relief.ground.cells)
        let lists = DEMTileLists { $0.sourceID == "copernicus1" ? all.subtracting([cell(45, 35)]) : all }
        let weighing = FetchWeights(relief: relief, lists: lists)
        try plant("COP1", ["N44E034"])
        let weights = await weighing.of(relief.store.sources.steps)
        XCTAssertEqual(
            weights,
            [FetchWork(downloads: 2, conversions: 2), FetchWork(downloads: 1, conversions: 1)]
        )
    }

    func testACachedBuildAsksForNoTileList() async throws {
        let build = context("copernicus1,copernicus3"), relief = Relief(build)
        let asked = Counter()
        let lists = DEMTileLists { _ in
            asked.increment()
            return []
        }
        let weighing = FetchWeights(relief: relief, lists: lists)
        try plant("COP1", ["N44E034", "N44E035", "N45E034", "N45E035"])
        let weights = await weighing.of(relief.store.sources.steps)
        XCTAssertEqual(weights, [FetchWork(downloads: 0, conversions: 0), FetchWork(downloads: 0, conversions: 0)])
        XCTAssertEqual(asked.value, 0)
    }

    /// All except those in the cache, as no index lists the published ones.
    func testViewfinderWeighsEachCellNotInTheCache() async throws {
        let build = context("view3"), relief = Relief(build)
        try plant("VIEW3", "N44E034", side: 1201) { _, _ in 5 }
        let weights = await FetchWeights(relief: relief, lists: DEMTileLists { _ in nil }).of(
            relief.store.sources.steps
        )
        XCTAssertEqual(weights, [FetchWork(downloads: 3, conversions: 0)])
    }

    func testATileListIsAskedOnceABuild() async throws {
        let build = context("copernicus1,copernicus3"), relief = Relief(build)
        let asked = Counter()
        let lists = DEMTileLists { _ in
            asked.increment()
            return nil
        }
        let weighing = FetchWeights(relief: relief, lists: lists)
        _ = await weighing.of(relief.store.sources.steps)
        _ = await weighing.of(relief.store.sources.steps)
        XCTAssertEqual(asked.value, 1)
    }

    func testADownloadedTileIsOnlyConverted() async throws {
        let build = context("copernicus1"), relief = Relief(build), source = CopernicusDEM.glo30
        Folders.ensure(source.tifCacheDirectory)
        addTeardownBlock { FileTools.removeIfPresent(source.tifCacheDirectory) }
        try FileTools.write(Data("tif".utf8), to: source.downloadedTif(cell(44, 34)))
        let all = Set(relief.ground.cells), lists = DEMTileLists { _ in all }
        let work = await FetchWeights(relief: relief, lists: lists).of(relief.store.sources.steps)
        XCTAssertEqual(work, [FetchWork(downloads: 3, conversions: 4)])
    }

    /// Marked as sea, they are requested from the next source.
    func testACellWithoutGroundIsLeftToTheNextSource() async throws {
        let build = context("gedtm1,view3"), relief = Relief(build), source = GEDTM30.v12
        Folders.ensure(source.cacheDirectory)
        try source.marks.leaveSea(cell(44, 34))
        try source.marks.leaveOutside(cell(44, 35))
        let work = await FetchWeights(relief: relief, lists: DEMTileLists { _ in nil }).of(
            relief.store.sources.steps
        )
        XCTAssertEqual(work, [FetchWork(downloads: 2, conversions: 2), FetchWork(downloads: 2, conversions: 0)])
    }

    /// Those after it may have all they need.
    func testTheDownloadsEndWithTheLastSourceThatHasOne() {
        let work = [3, 0, 2, 0].map { FetchWork(downloads: $0, conversions: 4) }
        XCTAssertEqual(work.indices.map { FetchWork.endsDownloads(at: $0, of: work) }, [false, false, true, true])
    }
}
