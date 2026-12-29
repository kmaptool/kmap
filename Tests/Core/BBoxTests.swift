import XCTest

@testable import kmap

final class BBoxTests: XCTestCase {
    func testAnEmptyBoxIsNotValidUntilItHasSeenAPoint() {
        XCTAssertFalse(BBox.empty.isValid)
        XCTAssertEqual(BBox.empty.display, "—")
        XCTAssertEqual(BBox.empty.demTileCount, 0)
        var box = BBox.empty
        box.extend(lon: 6.1, lat: 49.6)
        XCTAssertTrue(box.isValid)
        XCTAssertEqual(box, BBox(minLon: 6.1, minLat: 49.6, maxLon: 6.1, maxLat: 49.6))
    }

    func testExtendingGrowsInBothDirections() {
        var box = BBox.empty
        for point in [(6.5, 49.4), (5.7, 50.2), (6.0, 49.9)] {
            box.extend(lon: point.0, lat: point.1)
        }
        XCTAssertEqual(box, BBox(minLon: 5.7, minLat: 49.4, maxLon: 6.5, maxLat: 50.2))
    }

    func testSnappingGoesOutwardsOnEverySide() {
        // Snapped inwards, the edge of the map would have no contours.
        let box = BBox(minLon: 5.73, minLat: 49.45, maxLon: 6.53, maxLat: 50.18)
        XCTAssertEqual(box.snappedOutward(), BBox(minLon: 5, minLat: 49, maxLon: 7, maxLat: 51))
        // Already on whole degrees.
        let whole = BBox(minLon: 5, minLat: 49, maxLon: 7, maxLat: 51)
        XCTAssertEqual(whole.snappedOutward(), whole)
        XCTAssertEqual(
            whole.snappedOutward(margin: 0.5),
            BBox(minLon: 4, minLat: 48, maxLon: 8, maxLat: 52)
        )
    }

    func testSnappingWorksBelowTheEquatorAndWestOfGreenwich() {
        // Rounded towards 0, a southern box would be 1 degree too far north.
        let box = BBox(minLon: -71.2, minLat: -33.9, maxLon: -70.3, maxLat: -33.1)
        XCTAssertEqual(
            box.snappedOutward(),
            BBox(minLon: -72, minLat: -34, maxLon: -70, maxLat: -33)
        )
    }

    func testTheTileCountIsTheNumberOfDegreeCellsCovered() {
        XCTAssertEqual(
            BBox(minLon: 5.73, minLat: 49.45, maxLon: 6.53, maxLat: 50.18)
                .demTileCount,
            4
        )
        XCTAssertEqual(BBox(minLon: 0, minLat: 0, maxLon: 1, maxLat: 1).demTileCount, 1)
        // A point is still 1 cell.
        XCTAssertEqual(
            BBox(minLon: 6.1, minLat: 49.6, maxLon: 6.1, maxLat: 49.6)
                .demTileCount,
            1
        )
    }

    func testOneBoxRoundTheWholeWorldIsWhatRingsExistToAvoid() {
        // 1 box over 180 deg spans the globe, so `RegionIndex` keeps a box per ring.
        XCTAssertEqual(
            BBox(minLon: -180, minLat: 40, maxLon: 180, maxLat: 80)
                .demTileCount,
            360 * 40
        )
    }

    func testContainsIsInclusiveOnEveryEdge() {
        let box = BBox(minLon: 5, minLat: 49, maxLon: 7, maxLat: 51)
        XCTAssertTrue(box.contains(lat: 50, lon: 6))
        XCTAssertTrue(box.contains(lat: 49, lon: 5))
        XCTAssertTrue(box.contains(lat: 51, lon: 7))
        XCTAssertFalse(box.contains(lat: 48.9, lon: 6))
        XCTAssertFalse(box.contains(lat: 50, lon: 7.1))
    }

    func testDistanceIsZeroInsideAndGrowsOutwards() {
        let box = BBox(minLon: 0, minLat: 0, maxLon: 10, maxLat: 10)
        XCTAssertEqual(box.distance(toLat: 5, lon: 5), 0)
        XCTAssertEqual(box.distance(toLat: 5, lon: 10), 0)  // on the edge
        XCTAssertEqual(box.distance(toLat: 5, lon: 13), 3, accuracy: 1e-9)
        XCTAssertEqual(box.distance(toLat: -4, lon: 5), 4, accuracy: 1e-9)
        // Diagonally from a corner.
        XCTAssertEqual(box.distance(toLat: 13, lon: 14), 5, accuracy: 1e-9)
    }

    func testABoxSurvivesBeingWrittenToSettingsAndReadBack() throws {
        let box = BBox(minLon: -71.2, minLat: -33.9, maxLon: -70.3, maxLat: -33.1)
        let data = try JSONEncoder().encode(box)
        XCTAssertEqual(try JSONDecoder().decode(BBox.self, from: data), box)
    }

    func testABoxWithin180IsItsOnlySide() {
        let box = BBox(minLon: -10, minLat: 1, maxLon: 20, maxLat: 2)
        XCTAssertEqual(box.sidesOf180, [box])
        XCTAssertEqual(BBox.empty.sidesOf180.count, 1)
        let edge = BBox(minLon: 170, minLat: 1, maxLon: 180, maxLat: 2)
        XCTAssertEqual(edge.sidesOf180, [edge])
    }

    func testABoxAround0IsItsOnlySide() {
        let box = BBox(minLon: -3, minLat: -4, maxLon: 14, maxLat: 11)
        XCTAssertEqual(box.sidesOf180, [box])
        let point = BBox(minLon: 0, minLat: 0, maxLon: 0, maxLat: 0)
        XCTAssertEqual(point.sidesOf180, [point])
    }

    func testABoxAcross180IsItsTwoSides() {
        let east = BBox(minLon: 170, minLat: 1, maxLon: 180, maxLat: 2)
        let west = BBox(minLon: -180, minLat: 1, maxLon: -170, maxLat: 2)
        XCTAssertEqual(BBox(minLon: 170, minLat: 1, maxLon: 190, maxLat: 2).sidesOf180, [east, west])
        XCTAssertEqual(BBox(minLon: -190, minLat: 1, maxLon: -170, maxLat: 2).sidesOf180, [east, west])
    }

    func testABoxWhollyPast180IsBroughtRound() {
        XCTAssertEqual(
            BBox(minLon: 185, minLat: 1, maxLon: 190, maxLat: 2).sidesOf180,
            [BBox(minLon: -175, minLat: 1, maxLon: -170, maxLat: 2)]
        )
        XCTAssertEqual(
            BBox(minLon: -190, minLat: 1, maxLon: -185, maxLat: 2).sidesOf180,
            [BBox(minLon: 170, minLat: 1, maxLon: 175, maxLat: 2)]
        )
    }

    func testABoxRoundTheWorldStaysWhole() {
        let world = BBox(minLon: -180, minLat: -90, maxLon: 180, maxLat: 90)
        XCTAssertEqual(world.sidesOf180, [world])
    }

    func testABoxIsTurnedToTheNearestOfItsPlaces() {
        func turned(_ west: Double, _ east: Double, toward lon: Double) -> [Double] {
            let box = BBox(minLon: west, minLat: 1, maxLon: east, maxLat: 2).turned(toward: lon)
            return [box.minLon, box.maxLon]
        }
        XCTAssertEqual(turned(176, 183, toward: -178.5), [-184, -177])
        XCTAssertEqual(turned(176, 183, toward: 179.5), [176, 183])
        XCTAssertEqual(turned(-180, -177, toward: 179.5), [180, 183])
        XCTAssertEqual(turned(10, 20, toward: 15), [10, 20])
    }

    func testTheSharedGroundIsFoundOnBothSidesOf180() {
        let past = BBox(minLon: 178, minLat: 0, maxLon: 182, maxLat: 2)
        let west = BBox(minLon: -179.5, minLat: 1, maxLon: -178.5, maxLat: 3)
        XCTAssertEqual(past.shared(with: west), [BBox(minLon: -179.5, minLat: 1, maxLon: -178.5, maxLat: 2)])
        XCTAssertEqual(west.shared(with: past), past.shared(with: west))
        XCTAssertEqual(past.shared(with: past).count, 2)
        XCTAssertEqual(past.shared(with: BBox(minLon: 0, minLat: 0, maxLon: 1, maxLat: 1)), [])
    }

    func testADamagedOrEmptyBoxMovesNoOtherEdgeOfAUnion() {
        let box = BBox(minLon: 1, minLat: 42, maxLon: 2, maxLat: 43)
        XCTAssertEqual(box.union(.empty), box)
        XCTAssertEqual(BBox.empty.union(box), box)
        XCTAssertEqual(
            box.union(BBox(minLon: 1.5, minLat: 42.4, maxLon: 3, maxLat: -1)),
            BBox(minLon: 1, minLat: 42, maxLon: 3, maxLat: 43)
        )
    }
}
