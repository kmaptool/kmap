import XCTest

@testable import kmap

final class LineTidyingTests: XCTestCase {
    private func tidied(_ longitudes: [Double]) -> [Double] {
        var line = LineTidying(flatness: ContourTracer.defaultFlatness)
        for lon in longitudes { line.add((44, lon)) }
        return line.points.map(\.lon)
    }

    func testRepeatsAndTheMiddleOfAStraightRunAreDropped() {
        XCTAssertEqual(tidied([33, 33, 33.1, 33.2, 33.2, 33.4]), [33, 33.4])
    }

    func testABendIsKeptFromTheFlatnessOn() {
        for (bend, isKept) in [(0.9, false), (1.1, true)] {
            var line = LineTidying(flatness: ContourTracer.defaultFlatness)
            for (lat, lon) in [(0, 33), (bend, 33.1), (0, 33.2)] {
                line.add((44 + lat * ContourTracer.defaultFlatness, lon))
            }
            XCTAssertEqual(line.points.count == 3, isKept, "\(bend)")
        }
    }

    func testTheEndsOfALineThereAndBackAreKept() {
        XCTAssertEqual(tidied([33, 33.1, 33.2, 33.1, 33]), [33, 33.2, 33])
        XCTAssertEqual(tidied([33, 33.1, 32.8]), [33, 33.1, 32.8], "back past the start")
    }
}
