import XCTest

@testable import kmap

final class ObstacleKindTests: XCTestCase {
    private func kind(
        barrier: String? = nil,
        natural: String? = nil,
        waterway: String? = nil,
        manMade: String? = nil,
        building: String? = nil,
        railway: String? = nil
    ) -> ObstacleKind? {
        ObstacleKind.of(
            barrier: barrier,
            natural: natural,
            waterway: waterway,
            manMade: manMade,
            building: building,
            railway: railway
        )
    }

    func testTrainsAreAnObstacleAndTramsAreNot() {
        for value in ["rail", "light_rail", "narrow_gauge"] {
            XCTAssertEqual(kind(railway: value), .railway)
        }
        for value in ["tram", "disused", "abandoned", "construction", "platform", "station"] {
            XCTAssertNil(kind(railway: value))
        }
        XCTAssertTrue(ObstacleKind.railway.isImpassable)
    }

    /// Another tag on the way does not open it.
    func testAnImpassableKindGoesBeforeAPassableOne() {
        for railway in [kind(manMade: "embankment", railway: "rail"), kind(barrier: "guard_rail", railway: "rail")] {
            XCTAssertEqual(railway, .railway)
        }
        XCTAssertEqual(kind(natural: "cliff", building: "yes"), .building)
        XCTAssertEqual(kind(barrier: "toll_booth", building: "yes"), .building)
        XCTAssertEqual(kind(barrier: "fence", natural: "cliff"), .fence)
        XCTAssertEqual(kind(barrier: "wall", railway: "rail"), .fence)
    }

    func testAPlotBoundaryIsAFenceAndACrossableOneIsNot() {
        XCTAssertEqual(kind(barrier: "fence"), .fence)
        XCTAssertEqual(kind(barrier: "wall"), .fence)
        XCTAssertEqual(kind(barrier: "hedge"), .fence)
        XCTAssertEqual(kind(barrier: "kerb"), .barrier)
        XCTAssertEqual(kind(barrier: "guard_rail"), .barrier)
        XCTAssertEqual(kind(barrier: "chain"), .barrier)
    }

    func testAnUnknownBarrierIsStillABarrier() {
        XCTAssertEqual(kind(barrier: "something_new_in_2027"), .barrier)
    }

    func testTheNaturalWorldIsSortedByWhatItDoesToARoute() {
        XCTAssertEqual(kind(natural: "cliff"), .cliff)
        XCTAssertEqual(kind(natural: "arete"), .cliff)
        XCTAssertEqual(kind(natural: "gully"), .ravine)
        XCTAssertEqual(kind(natural: "gorge"), .ravine)
        XCTAssertEqual(kind(natural: "sinkhole"), .ravine)
        XCTAssertEqual(kind(waterway: "river"), .water)
        XCTAssertEqual(kind(waterway: "canal"), .water)
        // A stream can be crossed.
        XCTAssertNil(kind(waterway: "stream"))
        XCTAssertNil(kind(waterway: "ditch"))
        XCTAssertEqual(kind(manMade: "embankment"), .embankment)
        XCTAssertEqual(kind(manMade: "pier"), .embankment)
        XCTAssertEqual(kind(manMade: "breakwater"), .embankment)
        XCTAssertNil(kind(manMade: "surveillance"))
    }

    func testABuildingIsAnObstacleAndAnUntaggedWayIsNot() {
        XCTAssertEqual(kind(building: "yes"), .building)
        XCTAssertNil(kind())
    }

    func testAFenceABuildingAndRailsAreImpassable() {
        XCTAssertTrue(ObstacleKind.fence.isImpassable)
        XCTAssertTrue(ObstacleKind.building.isImpassable)
        XCTAssertTrue(ObstacleKind.railway.isImpassable)
        for kind in [ObstacleKind.cliff, .ravine, .water, .embankment, .barrier] {
            XCTAssertFalse(kind.isImpassable, "\(kind)")
        }
    }

    func testABuildingWithoutWallsIsNoObstacle() {
        for word in ["no", "roof", "carport"] { XCTAssertNil(kind(building: word), word) }
        XCTAssertEqual(kind(building: "house"), .building)
    }
}
