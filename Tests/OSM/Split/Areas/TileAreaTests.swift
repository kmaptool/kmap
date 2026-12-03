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

    func testThePartPastTheSeamIsCarriedRound() {
        let half = MapUnits.halfCircle
        let east = TileArea(minLat: 0, minLon: half - 100, maxLat: 10, maxLon: half + 50)
        XCTAssertEqual(east.acrossTheSeam, TileArea(minLat: 0, minLon: -half, maxLat: 10, maxLon: -half + 50))
        let west = TileArea(minLat: 0, minLon: -half - 50, maxLat: 10, maxLon: -half + 100)
        XCTAssertEqual(west.acrossTheSeam, TileArea(minLat: 0, minLon: half - 50, maxLat: 10, maxLon: half))
        XCTAssertNil(TileArea(minLat: 0, minLon: 0, maxLat: 10, maxLon: 10).acrossTheSeam)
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
