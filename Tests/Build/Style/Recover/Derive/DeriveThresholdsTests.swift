import XCTest

@testable import kmap

final class DeriveThresholdsTests: DeriveTestCase {
    func testAZoomSeenOnceIsNotABand() {
        var seed: Int64 = 0
        var yard = forCode(.area, 0x25, seed: &seed, [(["power": "substation"], 10)])
        for (n, id) in yard.sources.keys.sorted().enumerated() {
            yard.sightings[id] = SourceSighting(resolution: n == 0 ? 18 : 24)
        }
        yard.resolutions = [18: 1, 24: 9]
        let report = derive(["A25": yard])
        XCTAssertTrue(report.sheet.contains("[0x25 resolution 24-24]"), report.sheet)
    }

    func testAZoomWithAFewStraysHoldsNothing() {
        XCTAssertEqual(DeriveThresholds.held([24: 200, 23: 4, 22: 3]), [24, 23])
        XCTAssertEqual(DeriveThresholds.held([24: 9, 23: 2]), [24], "seen too seldom")
        XCTAssertEqual(DeriveThresholds.held([:]), [])
    }
}
