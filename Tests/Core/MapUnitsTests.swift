import XCTest

@testable import kmap

final class MapUnitsTests: XCTestCase {
    func testMapUnitsRoundTheWayTheOldSplitterRounded() {
        // As Java's Math.round.
        XCTAssertEqual(MapUnits.of(0), 0)
        XCTAssertEqual(MapUnits.of(180), 1 << 23)
        XCTAssertEqual(MapUnits.of(-180), -(1 << 23))
        XCTAssertEqual(MapUnits.of(90), 1 << 22)
        XCTAssertEqual(MapUnits.of(1e9), 1 << 23)
        XCTAssertEqual(MapUnits.of(-1e9), -(1 << 23))
        XCTAssertEqual(MapUnits.of(.nan), 1 << 23)
        // Halfway rounds up.
        let unit = 360.0 / Double(1 << 24)
        XCTAssertEqual(MapUnits.of(unit * 0.5), 1)
        XCTAssertEqual(MapUnits.of(-unit * 0.5), 0)
    }

    func testDegreesAndMapUnitsAgreeWithEachOther() {
        for units in [Int32(0), 1, -1, 1 << 20, -(1 << 20), 1 << 23, -(1 << 23)] {
            XCTAssertEqual(
                MapUnits.of(MapUnits.degrees(units)),
                units,
                "\(units)"
            )
        }
    }

    func testGrainIsTheResolutionThirteenGrid() {
        XCTAssertEqual(MapUnits.grain, 2048)
    }

    func testTheGridMaskAndShiftAreTheGrain() {
        XCTAssertEqual(1 << MapUnits.gridShift, MapUnits.grain)
        XCTAssertEqual(MapUnits.gridMask, MapUnits.grain - 1)
    }

    func testALongitudeAcrossTheSeamIsContinuedPastIt() {
        let half = MapUnits.halfCircle
        XCTAssertEqual(MapUnits.nearSide(-half + 10, of: half - 10), half + 10)
        XCTAssertEqual(MapUnits.nearSide(half - 10, of: -half + 10), -half - 10)
        XCTAssertEqual(MapUnits.nearSide(Int32(100), of: 200), 100)
        XCTAssertEqual(MapUnits.nearSide(-179.0, of: 179), 181)
        XCTAssertEqual(MapUnits.nearSide(179.0, of: -179), -181)
    }

    func testOnlyABoxRoundTheWholeCircleSpansEveryLongitude() {
        XCTAssertTrue(MapUnits.spansEveryLongitude(minLon: -180, maxLon: 180))
        XCTAssertFalse(MapUnits.spansEveryLongitude(minLon: -180, maxLon: 179.9))
    }
}
