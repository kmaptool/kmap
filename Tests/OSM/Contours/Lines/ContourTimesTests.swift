import XCTest

@testable import kmap

final class ContourTimesTests: XCTestCase {
    func testTheReportHasThePhasesAndTheCells() {
        var times = ContourTimes()
        times.add("load", 1)
        times.add("trace", 5)
        times.add("load", 1)
        times.cells = [
            ContourCellTime(name: "A", start: 0, seconds: 2, points: 300),
            ContourCellTime(name: "B", start: 0, seconds: 8, points: 700)
        ]
        let lines = times.lines(wall: 8, lanes: 4)
        XCTAssertEqual(lines[0], "contour timing: 8.0 s wall, 7.0 s of work in 4 lanes, 0.9 cores busy")
        XCTAssertTrue(lines[1].contains("load") && lines[1].contains("28.6% of work"), lines[1])
        XCTAssertTrue(lines[2].contains("trace"), lines[2])
        XCTAssertEqual(lines[3], "  2 cells; mean occupancy 1.2 lanes; 6.0 s (75%) below half the lanes")
        XCTAssertEqual(lines[4], "  slowest cells: B 8.0 s (starts at 0.0), A 2.0 s (starts at 0.0)")
        XCTAssertEqual(lines[5], "  1000 points, 7000.00 us of work each")
        XCTAssertEqual(lines.count, 6)
    }

    func testAStageWithoutCellsHasNoReport() {
        XCTAssertTrue(ContourTimes().lines(wall: 1, lanes: 1).isEmpty)
    }
}
