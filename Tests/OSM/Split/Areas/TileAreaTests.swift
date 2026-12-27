import XCTest

@testable import kmap

final class TileAreaTests: XCTestCase {
    func testAnAreaIsHalfOpenOnItsTopEdges() {
        let area = TileArea(minLat: 0, minLon: 0, maxLat: 2048, maxLon: 2048)
        XCTAssertTrue(area.contains(MapPoint(lat: 0, lon: 0)))
        XCTAssertTrue(area.contains(MapPoint(lat: 2047, lon: 2047)))
        XCTAssertFalse(area.contains(MapPoint(lat: 2048, lon: 0)))
        XCTAssertFalse(area.contains(MapPoint(lat: 0, lon: 2048)))
        XCTAssertFalse(area.contains(MapPoint(lat: -1, lon: 0)))
    }

    func testTheGridIsToldFromWhatIsOffIt() {
        XCTAssertTrue(TileArea(minLat: -2048, minLon: 0, maxLat: 2048, maxLon: 4096).isOnGrid)
        XCTAssertFalse(TileArea(minLat: 0, minLon: 0, maxLat: 2048, maxLon: 4097).isOnGrid)
    }

    func testASegmentMeetsTheAreaItCrossesWithBothEndsOutside() {
        let area = TileArea(minLat: 0, minLon: 0, maxLat: 100, maxLon: 100)
        func meets(_ a: (Int32, Int32), _ b: (Int32, Int32)) -> Bool {
            area.isMet(bySegmentFrom: MapPoint(lat: a.0, lon: a.1), to: MapPoint(lat: b.0, lon: b.1))
        }
        XCTAssertTrue(meets((-50, 50), (150, 60)), "right through")
        XCTAssertTrue(meets((50, 50), (500, 500)), "from inside")
        XCTAssertFalse(meets((-60, 50), (50, -60)), "past the corner")
        XCTAssertFalse(meets((200, 0), (200, 100)), "beside it")
    }

    private func area(_ minLat: Int32, _ minLon: Int32, _ maxLat: Int32, _ maxLon: Int32) -> TileArea {
        TileArea(minLat: minLat, minLon: minLon, maxLat: maxLat, maxLon: maxLon)
    }

    func testAreasMeetWhereTheyHaveGroundInCommon() {
        let one = area(0, 0, 100, 100)
        XCTAssertTrue(one.meets(area(99, 99, 200, 200)))
        XCTAssertTrue(one.meets(area(-50, 40, 200, 60)), "right through")
        for beside in [area(100, 0, 200, 100), area(0, 100, 100, 200), area(-100, 0, 0, 100), area(0, -100, 100, 0)] {
            XCTAssertFalse(one.meets(beside), "\(beside)")
        }
    }

    func testAnAreaEnclosesWhatIsNowherePastIt() {
        let one = area(0, 0, 100, 100)
        XCTAssertTrue(one.encloses(one))
        XCTAssertTrue(one.encloses(area(10, 10, 20, 20)))
        for past in [area(-1, 0, 9, 9), area(0, -1, 9, 9), area(0, 0, 101, 9), area(0, 0, 9, 101)] {
            XCTAssertFalse(one.encloses(past), "\(past)")
        }
    }

    func testAUnionIsTheBoxRoundBoth() {
        XCTAssertEqual(area(0, 10, 20, 30).union(area(-5, 12, 25, 20)), area(-5, 10, 25, 30))
        XCTAssertEqual(area(-5, 12, 25, 20).union(area(0, 10, 20, 30)), area(-5, 10, 25, 30))
    }

    func testAnAreaIsSeenFromAPointAcrossTheSeam() {
        let half = MapUnits.halfCircle, circle = MapUnits.circle
        let east = area(0, half - 100, 10, half)
        XCTAssertEqual(east.shifted(toSee: MapPoint(lat: 0, lon: half - 500)), east)
        XCTAssertEqual(
            east.shifted(toSee: MapPoint(lat: 0, lon: 500 - half)),
            area(0, half - 100 - circle, 10, half - circle)
        )
    }

    func testASegmentAcrossAnyCornerMeetsTheArea() {
        let area = TileArea(minLat: 0, minLon: 0, maxLat: 100, maxLon: 100)
        let corners: [(MapPoint, MapPoint)] = [
            ((-10, 20), (20, -10)), ((-10, 80), (20, 110)), ((80, -10), (110, 20)), ((110, 80), (80, 110))
        ]
        .map { (MapPoint(lat: $0.0.0, lon: $0.0.1), MapPoint(lat: $0.1.0, lon: $0.1.1)) }
        for (a, b) in corners {
            XCTAssertTrue(area.isMet(bySegmentFrom: a, to: b), "\(a) \(b)")
            XCTAssertTrue(area.isMet(bySegmentFrom: b, to: a), "\(b) \(a)")
        }
    }
}
