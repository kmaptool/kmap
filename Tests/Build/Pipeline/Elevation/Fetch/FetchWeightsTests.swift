import XCTest

@testable import kmap

final class FetchWeightsTests: ReliefTestCase {
    func testEachFetchWeighsTheCellsItWillFetch() async throws {
        let build = context("copernicus1,copernicus3"), relief = Relief(build.recipe)
        let weighing = FetchWeights(relief: relief, lists: DEMTileLists())
        let coverage = ElevationCost.tileCoverage
        defer { ElevationCost.tileCoverage = coverage }
        ElevationCost.tileCoverage = { flavor in
            flavor.sourceID == "copernicus1"
                ? ["N44E034", "N44E035", "N45E034"] : ["N44E034", "N44E035", "N45E034", "N45E035"]
        }
        try plant("COP1", ["N44E034"])
        let weights = await weighing.of(relief.store.sources.steps)
        XCTAssertEqual(weights, [2, 1])
    }

    func testACachedBuildAsksForNoTileList() async throws {
        let build = context("copernicus1,copernicus3"), relief = Relief(build.recipe)
        let weighing = FetchWeights(relief: relief, lists: DEMTileLists())
        let coverage = ElevationCost.tileCoverage
        defer { ElevationCost.tileCoverage = coverage }
        let asked = Locked(0)
        ElevationCost.tileCoverage = { _ in
            asked.withLock { $0 += 1 }
            return []
        }
        try plant("COP1", ["N44E034", "N44E035", "N45E034", "N45E035"])
        let weights = await weighing.of(relief.store.sources.steps)
        XCTAssertEqual(weights, [0, 0])
        XCTAssertEqual(asked.withLock { $0 }, 0)
    }

    func testATileListIsAskedOnceABuild() async throws {
        let build = context("copernicus1,copernicus3"), relief = Relief(build.recipe)
        let weighing = FetchWeights(relief: relief, lists: DEMTileLists())
        let coverage = ElevationCost.tileCoverage
        defer { ElevationCost.tileCoverage = coverage }
        let asked = Locked(0)
        ElevationCost.tileCoverage = { _ in
            asked.withLock { $0 += 1 }
            return nil
        }
        _ = await weighing.of(relief.store.sources.steps)
        _ = await weighing.of(relief.store.sources.steps)
        XCTAssertEqual(asked.withLock { $0 }, 1)
    }
}
