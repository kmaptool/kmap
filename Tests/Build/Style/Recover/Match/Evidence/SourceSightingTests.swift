import XCTest

@testable import kmap

final class SourceSightingTests: XCTestCase {
    func testPiecesOfOneZoomAddUpAndOfTwoZoomsTheCloserTells() {
        var sighting = SourceSighting(resolution: 20, extent: 90)
        sighting.add(SourceSighting(resolution: 24, extent: 60))
        sighting.add(SourceSighting(resolution: 24, extent: 50))
        sighting.add(SourceSighting(resolution: 18, extent: 70))
        XCTAssertEqual(sighting.finest, 24)
        XCTAssertEqual(sighting.extent, 110)
        XCTAssertEqual(sighting.levels, ZoomSet([18, 20, 24]))
    }

    func testAnObjectDrawnSeveralTimesIsNoLargerThanItself() {
        var far = SourceSighting(resolution: 20, extent: 7, whole: 9)
        for extent in [60.0, 50, 40] { far.add(SourceSighting(resolution: 24, extent: extent, whole: 100)) }
        XCTAssertEqual(far.extent, 100)
        far.add(SourceSighting(resolution: 18, extent: 7, whole: 9))
        XCTAssertEqual(far.extent, 100, "the closer zoom tells")
    }
}
