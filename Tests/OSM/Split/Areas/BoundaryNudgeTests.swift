import XCTest

@testable import kmap

final class BoundaryNudgeTests: XCTestCase {
    func testASharedBoundaryOnAPowerOfTwoMoves() {
        let round: Int32 = 1 << 21
        let before = [
            TileArea(minLat: 0, minLon: 0, maxLat: round, maxLon: 1000),
            TileArea(minLat: round, minLon: 0, maxLat: round + 100_000, maxLon: 1000)
        ]
        let after = BoundaryNudge.offPowersOfTwo(before)
        XCTAssertEqual(after[0].maxLat, round + MapUnits.grain)
        XCTAssertEqual(
            after[1].minLat,
            round + MapUnits.grain,
            "both sides must move together or the split stops partitioning"
        )
        XCTAssertEqual(after[0].minLat, 0, "an outer edge stays put")
        XCTAssertEqual(after[1].maxLat, round + 100_000)
    }

    /// Moved up, it would leave the area above no ground.
    func testABoundaryUnderA1CellAreaMovesDown() {
        let round: Int32 = 1 << 16
        let g = MapUnits.grain
        let before = [
            TileArea(minLat: 0, minLon: 0, maxLat: round, maxLon: 1000),
            TileArea(minLat: round, minLon: 0, maxLat: round + g, maxLon: 1000),
            TileArea(minLat: round + g, minLon: 0, maxLat: 2 * round, maxLon: 1000)
        ]
        let after = BoundaryNudge.offPowersOfTwo(before)
        XCTAssertTrue(after.allSatisfy { $0.maxLat > $0.minLat }, "\(after)")
        XCTAssertEqual(after[0].maxLat, round - g)
        XCTAssertEqual(after[1].minLat, round - g)
        XCTAssertEqual(after[1].maxLat, round + g)
    }

    /// The row under it would go to areas that do not span it.
    func testABoundaryUnderA1CellAreaWithNothingAboveAnotherStaysPut() {
        let round: Int32 = 1 << 16
        let g = MapUnits.grain
        let before = [
            TileArea(minLat: 0, minLon: 0, maxLat: round, maxLon: 10 * g),
            TileArea(minLat: round, minLon: 0, maxLat: round + g, maxLon: 10 * g),
            TileArea(minLat: 0, minLon: 20 * g, maxLat: round, maxLon: 30 * g)
        ]
        let after = BoundaryNudge.offPowersOfTwo(before)
        XCTAssertEqual(after[2].maxLat, round, "its top row would be in no area")
        XCTAssertEqual(after[0].maxLat, round)
        XCTAssertEqual(after[1].minLat, round)
    }

    func testABoundaryWithNothingAcrossPartOfItMovesDownInstead() {
        // The upper area is wider than the lower: moved up, a row of it would be in no tile.
        let round: Int32 = 1 << 21
        let before = [
            TileArea(minLat: 0, minLon: 0, maxLat: round, maxLon: 1000),
            TileArea(minLat: round, minLon: 0, maxLat: round + 100_000, maxLon: 2000)
        ]
        let after = BoundaryNudge.offPowersOfTwo(before)
        XCTAssertEqual(after[0].maxLat, round - MapUnits.grain)
        XCTAssertEqual(after[1].minLat, round - MapUnits.grain)
    }

    func testABoundaryCoveredNeitherWayStaysPut() {
        let round: Int32 = 1 << 21
        let before = [
            TileArea(minLat: 0, minLon: 0, maxLat: round, maxLon: 1000),
            TileArea(minLat: round, minLon: 500, maxLat: round + 100_000, maxLon: 2000)
        ]
        let after = BoundaryNudge.offPowersOfTwo(before)
        XCTAssertEqual(after[0].maxLat, round)
        XCTAssertEqual(after[1].minLat, round)
    }

    func testABoundaryMetByTwoAreasBelowMoves() {
        let round: Int32 = 1 << 21
        let before = [
            TileArea(minLat: 0, minLon: 0, maxLat: round, maxLon: 1000),
            TileArea(minLat: 0, minLon: 1000, maxLat: round, maxLon: 2000),
            TileArea(minLat: round, minLon: 0, maxLat: round + 100_000, maxLon: 2000)
        ]
        let after = BoundaryNudge.offPowersOfTwo(before)
        XCTAssertEqual(after.map(\.maxLat).prefix(2), [round + MapUnits.grain, round + MapUnits.grain])
        XCTAssertEqual(after[2].minLat, round + MapUnits.grain)
    }

    func testAnOuterEdgeOnAPowerOfTwoStaysPut() {
        let round: Int32 = 1 << 21
        let before = [TileArea(minLat: round, minLon: 0, maxLat: round + 100_000, maxLon: 1000)]
        XCTAssertEqual(BoundaryNudge.offPowersOfTwo(before).first?.minLat, round)
    }

    func testOrdinaryBoundariesAreLeftAlone() {
        // Where the alignment grid puts a boundary.
        let plain: Int32 = 2_084_864  // lat 44.73633, 12 trailing zeros
        let before = [
            TileArea(minLat: 0, minLon: 0, maxLat: plain, maxLon: 1000),
            TileArea(minLat: plain, minLon: 0, maxLat: plain + 4096, maxLon: 1000)
        ]
        let after = BoundaryNudge.offPowersOfTwo(before)
        XCTAssertEqual(after[0].maxLat, plain)
        XCTAssertEqual(after[1].minLat, plain)
    }

    func testANudgedListIsNotNudgedAgain() {
        let round: Int32 = 1 << 21
        let before = [
            TileArea(minLat: 0, minLon: 0, maxLat: round, maxLon: 1000),
            TileArea(minLat: round, minLon: 0, maxLat: round + 100_000, maxLon: 1000)
        ]
        let once = BoundaryNudge.offPowersOfTwo(before)
        let twice = BoundaryNudge.offPowersOfTwo(once)
        XCTAssertEqual(twice.map(\.maxLat), once.map(\.maxLat))
        XCTAssertEqual(twice.map(\.minLat), once.map(\.minLat))
    }

    func testABoundaryOnTheEquatorStaysPut() {
        let areas = [
            TileArea(minLat: -100_000, minLon: 0, maxLat: 0, maxLon: 1000),
            TileArea(minLat: 0, minLon: 0, maxLat: 100_000, maxLon: 1000)
        ]
        XCTAssertEqual(BoundaryNudge.offPowersOfTwo(areas), areas)
    }
}
