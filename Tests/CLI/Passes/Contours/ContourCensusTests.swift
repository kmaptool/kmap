import XCTest

@testable import kmap

final class ContourCensusTests: XCTestCase {
    func testTheCensusCountsLinesPointsAndRepeats() {
        let census = ContourCensus(of: [
            Contours.Line(elevation: 10, points: [(0, 0), (0, 0), (0, 1)], closed: false),
            Contours.Line(elevation: 20, points: [(0, 0), (1, 1), (1, 0), (0, 0)], closed: true),
            Contours.Line(elevation: 20, points: [(5, 5)], closed: false)
        ])
        XCTAssertEqual(census.line, "lines 3, vertices 8, closed 1, levels 2, repeated 1, longest 4")
        XCTAssertEqual(ContourCensus(of: []).line, "lines 0, vertices 0, closed 0, levels 0, repeated 0, longest 0")
    }
}
