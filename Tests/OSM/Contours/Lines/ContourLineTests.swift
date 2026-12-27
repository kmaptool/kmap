import XCTest

@testable import kmap

final class ContourLineTests: XCTestCase {
    func testALineLongerThanTheLimitIsCutAndTheHalvesStillJoin() {
        // The pieces share the point of the cut, or the contour would break.
        var points: [(lat: Double, lon: Double)] = []
        for i in 0..<(ContourLine.mostPoints * 2 + 5) {
            points.append((lat: 44 + Double(i) * 1e-6, lon: 33))
        }
        let line = ContourLine(elevation: 100, points: points, closed: false)
        let pieces = line.ways
        XCTAssertGreaterThan(pieces.count, 1)
        XCTAssertEqual(
            pieces.reduce(0) { $0 + $1.points.count } - (pieces.count - 1),
            points.count
        )
        for i in 1..<pieces.count {
            XCTAssertEqual(pieces[i - 1].points.last?.lat, pieces[i].points.first?.lat)
            XCTAssertEqual(pieces[i - 1].points.last?.lon, pieces[i].points.first?.lon)
        }
        XCTAssertTrue(pieces.allSatisfy { $0.points.count <= ContourLine.mostPoints })
    }

    func testAShortLineIsLeftWhole() {
        let line = ContourLine(
            elevation: 100,
            points: [(44, 33), (44.1, 33.1)],
            closed: false
        )
        XCTAssertEqual(line.ways.count, 1)
    }
}
