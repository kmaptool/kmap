import XCTest

@testable import kmap

final class MapFrameTests: GroundTestCase {
    func testTheFrameIsTheRectangleAroundTheTiles() {
        assertBox(frame([[10, 50, 12, 51], [14, 49, 15, 52]]), [10, 49, 15, 52])
        XCTAssertFalse(frame([]).isValid)
    }

    func testAFrameAcross180RunsThroughIt() {
        assertBox(frame([[176, -20, 184, -15]]), [176, -20, 184, -15])
        assertBox(frame([[176, -20, 184, -15], [-178, -19, -170, -16]]), [176, -20, 190, -15])
        assertBox(frame([[170, 60, 180, 65], [-180, 61, -160, 66]]), [170, 60, 200, 66])
        // Far apart: the shorter way round is through 180 deg.
        assertBox(frame([[-100, 10, -90, 20], [100, 10, 110, 20]]), [100, 10, 270, 20])
        assertBox(frame([[-60, 10, -50, 20], [50, 10, 60, 20]]), [-60, 10, 60, 20])
    }

    private func frame(_ tiles: [[Double]]) -> BBox {
        MapFrame.around(tiles.map { BBox(minLon: $0[0], minLat: $0[1], maxLon: $0[2], maxLat: $0[3]) })
    }
}
