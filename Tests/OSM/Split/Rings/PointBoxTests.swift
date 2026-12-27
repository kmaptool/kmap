import XCTest

@testable import kmap

final class PointBoxTests: XCTestCase {
    func testTheEdgesOfTheBoxAreInIt() {
        let box = PointBox(round: [MapPoint(lat: 10, lon: 20), MapPoint(lat: 5, lon: 30)])
        func meets(_ minLat: Int32, _ minLon: Int32) -> Bool {
            box.meets(TileArea(minLat: minLat, minLon: minLon, maxLat: minLat + 5, maxLon: minLon + 5))
        }
        XCTAssertEqual(box.centre, MapPoint(lat: 7, lon: 25))
        XCTAssertTrue(meets(10, 30), "its last corner")
        XCTAssertFalse(meets(11, 30))
        XCTAssertFalse(meets(0, 20), "the tile's top edge is not in the tile")
        XCTAssertFalse(PointBox(round: []).meets(TileArea(minLat: -9, minLon: -9, maxLat: 9, maxLon: 9)))
    }
}
