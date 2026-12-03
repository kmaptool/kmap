import XCTest

@testable import kmap

final class GridSnapTests: XCTestCase {
    private func row(_ edges: [Int32]) -> [TileArea] {
        zip(edges, edges.dropFirst()).map { TileArea(minLat: 0, minLon: $0, maxLat: 2048, maxLon: $1) }
    }

    func testAreasOnTheGridStayAsTheyAre() {
        let areas = row([-4096, 0, 2048])
        XCTAssertEqual(GridSnap.snapped(areas), areas)
    }

    func testSharedEdgesMoveTogetherAndOuterOnesOutwards() {
        XCTAssertEqual(GridSnap.snapped(row([-100, 3000, 5200, 8200])), row([-2048, 2048, 6144, 10240]))
        XCTAssertEqual(GridSnap.snapped(row([2047, 3072, 4097])), row([0, 4096, 6144]))
    }

    func testAreasThatDoNotOverlapNeverComeToAndNoGroundOfTheMapIsLost() {
        var random = SplitMix64(state: 77)
        for _ in 0..<500 {
            let edges = Set((0..<8).map { _ in Int32.random(in: -30_000...30_000, using: &random) }).sorted()
            let before = row(edges), after = GridSnap.snapped(before)
            XCTAssertTrue(after.allSatisfy(\.isOnGrid))
            for (left, right) in zip(after, after.dropFirst()) { XCTAssertEqual(left.maxLon, right.minLon) }
            XCTAssertLessThanOrEqual(after[0].minLon, before[0].minLon)
            XCTAssertGreaterThanOrEqual(after[after.count - 1].maxLon, before[before.count - 1].maxLon)
            XCTAssertEqual(GridSnap.snapped(after), after)
        }
    }

    func testAnOuterEdgeInsideTheMapsFrameGoesOutwardsToo() {
        let steps = [
            TileArea(minLat: 0, minLon: 0, maxLat: 4096, maxLon: 10240),
            TileArea(minLat: 4096, minLon: 3200, maxLat: 8192, maxLon: 8000)
        ]
        XCTAssertEqual(GridSnap.snapped(steps)[0], steps[0])
        XCTAssertEqual(GridSnap.snapped(steps)[1], TileArea(minLat: 4096, minLon: 2048, maxLat: 8192, maxLon: 8192))
    }

    func testAreasAGapThinnerThanACellApartDoNotComeToOverlap() {
        func lons(_ edges: [(Int32, Int32)]) -> [[Int32]] {
            GridSnap.snapped(edges.map { TileArea(minLat: 0, minLon: $0.0, maxLat: 2048, maxLon: $0.1) })
                .map { [$0.minLon, $0.maxLon] }
        }
        XCTAssertEqual(lons([(0, 5000), (5100, 8192)]), [[0, 4096], [4096, 8192]])
        XCTAssertEqual(lons([(0, 4100), (6100, 8192)]), [[0, 4096], [6144, 8192]])
        XCTAssertEqual(
            lons([(0, 4096), (6000, 8192)]),
            [[0, 4096], [4096, 8192]],
            "an end on a line is in no one's way"
        )
        XCTAssertEqual(lons([(100, 200)]), [[0, 2048]])
    }
}
