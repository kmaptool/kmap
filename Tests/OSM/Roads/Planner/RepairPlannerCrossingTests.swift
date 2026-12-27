import XCTest

@testable import kmap

/// Roads that cross without a common node.
final class RepairPlannerCrossingTests: RepairPlannerTestCase {
    private let roads: [[(Double, Double)]] = [[(-60, 0), (60, 0)], [(0, -60), (0, 60)]]

    private func planned(
        _ network: RoadNetwork,
        earlier: [RepairChange] = [],
        outline: RegionOutline? = nil
    ) -> RepairPlan {
        let loose = LooseEnds(of: network)
        let onePlace = OnePlaceSearch(network: network, loose: loose, limit: 5, outline: outline).find()
        return plan(network, earlier: earlier, onePlace: onePlace)
    }

    /// By way, where the new nodes are along it.
    private func inserts(_ plan: RepairPlan) -> [Int32: [Int64]] {
        plan.inserts.mapValues { $0.sorted { $0.place < $1.place }.map(\.node) }
    }

    func testTheRoadsGetANewNode() throws {
        let network = laid(roads), plan = planned(network)
        let node = network.freeID
        XCTAssertEqual(inserts(plan), [0: [node], 1: [node]])
        XCTAssertEqual(plan.crossed, 1)
        XCTAssertEqual(plan.landings.map(\.node), [node])
        let place = metres((plan.landings[0].lat, plan.landings[0].lon))
        XCTAssertEqual(place.east, 0, accuracy: 0.001)
        XCTAssertEqual(place.north, 0, accuracy: 0.001)
        XCTAssertTrue(plan.moves.isEmpty && plan.merges.isEmpty)
    }

    func testEachCrossingHasItsNode() {
        let plan = planned(laid(roads + [[(30, -60), (30, 60)]]))
        XCTAssertEqual(plan.crossed, 2)
        XCTAssertEqual(Set(plan.landings.map(\.node)).count, 2)
        XCTAssertEqual(inserts(plan)[0], [inserts(plan)[1], inserts(plan)[2]].compactMap { $0?.first })
    }

    func testRoadsThatCrossInOnePlaceHaveOneNode() {
        let plan = planned(laid(roads + [[(-40, -40), (40, 40)]]))
        XCTAssertEqual(plan.crossed, 1)
        XCTAssertEqual(inserts(plan).values.map(\.count), [1, 1, 1])
        XCTAssertEqual(Set(inserts(plan).values.joined()).count, 1)
    }

    /// The crossings are 3 cm from each other.
    func testRoadsThatCrossNearlyInOnePlaceHaveOneNode() {
        let plan = planned(laid(roads + [[(-40, -39.97), (40, 40.03)]]))
        XCTAssertEqual(plan.crossed, 1)
        XCTAssertEqual(Set(inserts(plan).values.joined()).count, 1)
    }

    func testAnObstacleInThePlaceShutsIt() {
        let square: [(Double, Double)] = [(-9, 0), (9, 0), (9, 9), (-9, 9), (-9, 0)]
        for (kind, word) in [(ObstacleKind.fence, "fence"), (.building, "building"), (.barrier, "gate")] {
            XCTAssertEqual(planned(laid(roads, obstacles: [(kind, word, square)])).crossed, 0, word)
        }
        XCTAssertEqual(planned(laid(roads, obstacles: [(.fence, "fence", square.map { ($0, $1 + 3) })])).crossed, 1)
    }

    /// Within the slip of the place.
    func testABarrierOrADeadEndByThePlaceShutsIt() {
        for (north, count) in [(0.5, 0), (2, 1)] {
            var network = laid([roads[0], [(0, -60), (0, north), (0, 60)]])
            XCTAssertEqual(planned(network).crossed, 1)
            network.barriers = [4]
            XCTAssertEqual(planned(network).crossed, count)
            (network.barriers, network.noExit) = ([], [4])
            XCTAssertEqual(planned(network).crossed, count)
        }
    }

    /// The road that crosses may go under it. 1 segment farther on it does not.
    func testABridgeAtTheEndOfASegmentShutsThePlace() {
        for (node, count) in [(Int64(4), 0), (5, 1)] {
            var network = laid([roads[0], [(0, -60), (0, 9), (0, 30)], [(0, 9), (9, 60)]])
            network.refs[5] = node
            network.level = [0, 0, RoadLevel.of(layer: "1", bridge: "yes", tunnel: "no")]
            XCTAssertEqual(planned(network).crossed, count)
            network.level = [0, 0, 0]
            XCTAssertEqual(planned(network).crossed, 1)
        }
    }

    /// Its end moves back to the other road.
    func testARoadThatStopsJustPastTheOtherIsRepairedByItsEnd() {
        let plan = planned(laid([roads[0], [(0, 60), (0, -3)]]))
        XCTAssertEqual(plan.crossed, 0)
        XCTAssertEqual(plan.moves.count, 1)
        XCTAssertEqual(planned(laid([roads[0], [(0, 60), (0, -9)]])).crossed, 1)
    }

    /// Its end is joined to a nearer road, or stays where a wall is before it.
    func testARoadIsCrossedWhereItsEndIsNotMovedBackToIt() {
        let past: [(Double, Double)] = [(0, 60), (0, -3)]
        let nearer = planned(laid([roads[0], past, [(-30, -4), (30, -4)]]))
        XCTAssertEqual(nearer.crossed, 1)
        XCTAssertEqual(nearer.counts[.joined], 1)
        for (end, wall) in [(-3.0, -2.0), (-0.9, -0.9), (-0.5, -0.3)] {
            let door = [(0.0, 60.0), (0, end)], building = [(-9.0, wall), (9, wall)]
            let shut = planned(laid([roads[0], door], obstacles: [(.building, "building", building)]))
            XCTAssertEqual(shut.crossed, 1, "\(end)")
            XCTAssertTrue(shut.moves.isEmpty)
        }
        XCTAssertEqual(planned(laid([roads[0], [(0, 60), (0, -0.9)]])).crossed, 0, "its end is moved back")
    }

    /// The node of the third road is within the slip of the crossing, on the same segments or not.
    func testRoadsThatHaveMetInTheNodeOfAnotherAreNotCrossed() {
        for road in [[(-60.0, 0.0), (60, 0)], [(-60, 0), (0.4, 0), (60, 0)]] {
            let plan = planned(laid([road, [(-60, -11.4), (60, 11.4)], [(-9, 60), (0.5, 0.0475), (9, 60)]]))
            XCTAssertEqual(plan.attached, 2)
            XCTAssertEqual(plan.crossed, 0)
        }
    }

    func testRoadsWithACommonNodeByThePlaceHaveMet() {
        for (north, count) in [(0.5, 0), (3, 1)] {
            var network = laid([
                [(-60, 0), (60, 0), (60, 60), (0, north), (-60, 60)], [(0, -60), (0, north), (9, 60)]
            ])
            network.refs[6] = 4
            XCTAssertEqual(planned(network).crossed, count)
        }
    }

    /// The node there is put into the other road.
    func testANodeInThePlaceIsUsed() {
        let plan = planned(laid([[(-60, 0), (0, 0.03), (60, 0)], roads[1]]))
        XCTAssertEqual(plan.crossed, 0)
        XCTAssertEqual(inserts(plan), [1: [2]])
    }

    func testARegionBeforeHasJoinedThem() {
        let network = laid(roads), first = planned(network)
        let second = planned(network, earlier: first.changes)
        XCTAssertEqual(second.crossed, 0)
        XCTAssertTrue(second.changes.isEmpty)
        XCTAssertEqual(inserts(second), inserts(first))
    }

    func testAPlacePastTheOutlineIsLeft() {
        let (a, b) = (place((20, -9)), place((40, 9)))
        let square = OutlineRing(points: [(a.lon, a.lat), (b.lon, a.lat), (b.lon, b.lat), (a.lon, b.lat)])
        let network = laid(roads + [[(30, -60), (30, 60)]])
        XCTAssertEqual(planned(network, outline: RegionOutline(rings: [square])).crossed, 1)
    }

    /// The detour by the crossing is known to the ends.
    func testAnEndWithAWayRoundByTheCrossingIsLeft() {
        let plan = planned(laid([roads[0], [(0, -60), (0, 40), (30, 40), (30, 2)]]))
        XCTAssertEqual(plan.crossed, 1)
        XCTAssertEqual(plan.counts, [.alreadyJoined: 1])
    }
}
