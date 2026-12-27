import XCTest

@testable import kmap

final class ObstacleCrossingTests: XCTestCase {
    private func isCrossed(_ a: (Double, Double), _ b: (Double, Double)) -> Bool {
        let there = ObstacleCrossing.crosses((0, 0), (0, 1), a, b),
            back = ObstacleCrossing.crosses((0, 1), (0, 0), b, a)
        XCTAssertEqual(there, back)
        return there
    }

    func testAnObstacleAcrossTheLinkIsCrossed() {
        XCTAssertTrue(isCrossed((-1, 0.5), (1, 0.5)))
        XCTAssertFalse(isCrossed((1, 0.5), (2, 0.5)), "to 1 side")
        XCTAssertFalse(isCrossed((-1, 2), (1, 2)), "past the end")
    }

    func testATouchAtAnEndIsNoCrossing() {
        XCTAssertFalse(isCrossed((-1, 0), (1, 0)))
        XCTAssertFalse(isCrossed((0, 1), (1, 1)))
    }

    func testAnObstacleThatEndsOnTheLinkIsCrossed() {
        XCTAssertTrue(isCrossed((0, 0.5), (1, 0.5)))
    }

    /// As a gate mapped as a way between 2 roads.
    func testAnObstacleThatIsTheGapIsCrossed() {
        XCTAssertTrue(isCrossed((0, 0), (0, 1)))
    }

    /// A corner on the link counts by the sides that its neighbours are on.
    func testOnlyALineThatChangesSidesPasses() {
        for (line, count) in [
            ([(-1, 0.5), (1, 0.5)], 1), ([(-1, 0.5), (0, 0.5), (1, 0.5)], 1), ([(-1, 0.4), (0, 0.5), (-1, 0.6)], 0),
            ([(-1, 0.4), (0, 0.4), (0, 0.6), (1, 0.6)], 1), ([(0, 0.5), (1, 0.5)], 0), ([(-1, 2), (0, 2), (1, 2)], 0),
            ([(-1, 0.3), (1, 0.3), (1, 0.6), (-1, 0.6), (-1, 0.3)], 2),
            ([(0, 0.3), (1, 0.4), (-1, 0.6), (0, 0.3)], 2), ([(0, 0.3), (1, 0.4), (1, 0.2), (0, 0.3)], 0),
            ([(0, 0.2), (0, 0.8)], 0)
        ] as [([(Double, Double)], Int)] {
            for line in [line, line.reversed()] {
                XCTAssertEqual(ObstacleCrossing.passes(line, (0, 0), (0, 1)), count, "\(line)")
            }
        }
    }

    func testAPlaceOnASideOfATriangleIsNotInIt() {
        for triangle in [((0.0, 0.0), (0.0, 4.0), (4.0, 0.0)), ((4.0, 0.0), (0.0, 4.0), (0.0, 0.0))] {
            XCTAssertTrue(ObstacleCrossing.isInside((1, 1), of: triangle))
            for place in [(0.0, 1.0), (2, 2), (0, 0), (3, 3), (-1, 1)] {
                XCTAssertFalse(ObstacleCrossing.isInside(place, of: triangle), "\(place)")
            }
        }
    }
}
