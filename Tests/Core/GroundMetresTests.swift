import XCTest

@testable import kmap

final class GroundMetresTests: XCTestCase {
    private let metre = 1 / GroundMetres.perDegree

    func testDistanceToASegmentIsMeasuredInMetres() {
        let kx = GroundMetres.perDegree * cos(45 * .pi / 180)
        // A point 10 m north of a segment that runs east.
        let (distance, along) = GroundMetres.project(
            45 + 10 * metre,
            33.0,
            45,
            32.9,
            45,
            33.1,
            kx
        )
        XCTAssertEqual(distance, 10, accuracy: 0.1)
        XCTAssertEqual(along, 0.5, accuracy: 0.01)
    }

    func testAPointBeyondTheEndOfASegmentMeasuresToTheEnd() {
        let kx = GroundMetres.perDegree
        // Past the end: the nearest place is that end.
        let (distance, along) = GroundMetres.project(0, 0.001, 0, 0, 0, 0.0005, kx)
        XCTAssertEqual(along, 1)
        XCTAssertEqual(distance, 0.0005 * GroundMetres.perDegree, accuracy: 0.5)

        let (before, at) = GroundMetres.project(0, -0.001, 0, 0, 0, 0.0005, kx)
        XCTAssertEqual(at, 0)
        XCTAssertEqual(before, 0.001 * GroundMetres.perDegree, accuracy: 0.5)
    }

    func testASegmentOfZeroLengthIsStillMeasurable() {
        // A division by a length of 0 would give NaN, which is false in every comparison.
        let (distance, along) = GroundMetres.project(
            0,
            10 * metre,
            0,
            0,
            0,
            0,
            GroundMetres.perDegree
        )
        XCTAssertEqual(distance, 10, accuracy: 0.1)
        XCTAssertEqual(along, 0)
        XCTAssertFalse(distance.isNaN)
    }

    func testAPointOnTheSegmentIsAtNoDistance() {
        let (distance, _) = GroundMetres.project(
            0,
            0.00025,
            0,
            0,
            0,
            0.0005,
            GroundMetres.perDegree
        )
        XCTAssertEqual(distance, 0, accuracy: 1e-6)
    }
}
