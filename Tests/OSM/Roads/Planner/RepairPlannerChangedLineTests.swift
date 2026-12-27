import XCTest

@testable import kmap

/// A gap at a line that a repair before has changed.
final class RepairPlannerChangedLineTests: RepairPlannerTestCase {
    /// The end of the first road is moved east onto the second. The third stops short of its old
    /// place, and put in there, it would lead the first one back.
    func testAMovedLineIsMetWhereItIsNow() throws {
        let network = laid([
            [(0.86, 7.34), (141.81, 58.65)], [(5.12, 0.2), (38.07, 599.3)],
            [(-4.02, 7.73), (-5.3, 10.44), (-23.52, -13.39)]
        ])
        let plan = plan(network), moved = metres(try XCTUnwrap(plan.moves[1]))
        XCTAssertGreaterThan(moved.east, 5)
        for insert in plan.inserts[0] ?? [] { XCTAssertGreaterThanOrEqual(metres(insert.at).east, moved.east) }
        XCTAssertNotEqual(plan.decisions.last?.verdict, .joined, "it is past the limit now")
    }

    /// The segment has its nodes of the repair as if they were mapped.
    func testTheWayRoundDoesNotDependOnThePointsOfTheLine() {
        let mains: [[(Double, Double)]] = [
            [(-1000, 0), (1000, 0)], [(-1000, 0), (-5, 0), (5, 0), (15, 0), (1000, 0)]
        ]
        for main in mains {
            var network = laid([main, [(0, 2), (0, 30)], [(10, 2), (10, 30), (0, 30)]])
            // The 2 side roads meet.
            network.refs[network.refs.count - 1] = network.refs[main.count + 1]
            XCTAssertEqual(plan(network).counts, [.joined: 1, .alreadyJoined: 1], "\(main.count)")
        }
    }

    /// The end of the second road is moved to the first one before it meets the bollard.
    func testABarrierStaysOnItsRoadAlsoInALaterMerge() {
        var network = laid([[(0, 0), (-60, 0)], [(2, 0), (4, -60)], [(2, 1.7), (30, 60)]])
        network.barriers = [5]
        let plan = plan(network)
        XCTAssertEqual(plan.counts[.joined], 2)
        XCTAssertNil(plan.merges[5])
        XCTAssertEqual(plan.standing(1), 5)
        XCTAssertEqual(plan.standing(3), 5)
        XCTAssertNotNil(plan.moves[5])
    }

    /// The first 2 meet between them. The line of the third is nearer to that place than its end.
    func testAnEndThatIsFixedIsMetByTheEndOfTheOtherLine() {
        let network = laid([[(0, 0.6), (5, 60)], [(-60, 20), (0, 0)], [(-2, -0.4), (60, -0.4)]])
        let result = plan(network)
        XCTAssertEqual(result.standing(5), result.standing(1))
        XCTAssertEqual(result.counts, [.joined: 2, .sameNode: 3], "\(result.decisions)")
    }

    /// Of a way of 0.6 m both ends are at 1 end of another.
    func testAWayIsNotFoldedIntoANode() {
        let network = laid([[(0, 0), (100, 0)], [(-0.3, 0.3), (-0.3, -0.3)]])
        let plan = plan(network)
        XCTAssertNotEqual(plan.standing(3), plan.standing(4))
    }

    // MARK: Obstacles without a common node

    /// A way 30 cm long. Its ends are merged into the 2 roads one after the other.
    func testAWayBetweenMergedEndsIsNotFoldedEither() {
        let network = laid([[(-600, 0), (0, 0)], [(0, 0.3), (0, 0)], [(0, 0), (3, 0.6)]])
        let result = plan(network)
        for way in 0..<network.wayCount {
            let refs = network.refs[network.points(of: way)].map(result.standing)
            XCTAssertGreaterThan(Set(refs).count, 1, "\(way): \(refs)")
        }
    }

    /// The first road turns back past its own end, 2 cm from the end merged into it. Its loop is
    /// closed, once.
    func testAnEndMergedIntoALineIsNotPutIntoItAgain() {
        let result = plan(laid([[(0, 0), (0, 3), (0.06, 3), (0.06, -60)], [(0.04, 0), (60, 1)]]))
        XCTAssertEqual(result.merges.count, 1)
        XCTAssertEqual(result.inserts.mapValues(\.count), [0: 1])
    }

    /// The fence is beside the gap, between the end of the other road and the middle.
    func testTheOtherEndIsNotMovedOverAFence() {
        let roads = [[(-60.0, 0.0), (0, 0)], [(2, -2), (2, 60)]]
        XCTAssertEqual(plan(laid(roads)).merges.count, 1)
        let result = plan(laid(roads, obstacles: [(.fence, "fence", [(1.1, -1.9), (1.9, -1.1)])]))
        XCTAssertTrue(result.merges.isEmpty)
        XCTAssertEqual(result.counts[.joined], 1)
        XCTAssertEqual(result.inserts.count, 1)
    }

    /// Halfway between them, or under the other end, 1 cm from it.
    func test2EndsDoNotMeetOnAFence() {
        let roads = [[(-60.0, 0.0), (0, 0)], [(2, 0), (60, 0)]]
        XCTAssertEqual(plan(laid(roads)).merges.count, 1)
        for east in [1, 1.99] {
            let fence = [(east, 0), (east, 30.0)]
            XCTAssertTrue(plan(laid(roads, obstacles: [(.fence, "fence", fence)])).merges.isEmpty, "\(east)")
        }
    }

    func testAnEndOnALineIsShutInByIt() {
        for (kind, word) in [(ObstacleKind.fence, "fence"), (.building, "building"), (.barrier, "gate")] {
            for north in [0.0, 0.01, -0.01] {
                let network = laid(
                    [[(0, 0), (0, -60)], [(-50, 3), (50, 3)]],
                    obstacles: [(kind, word, [(-20, north), (20, north)])]
                )
                XCTAssertEqual(plan(network, bridging: true).counts, [.stopped(word): 1], "\(word) \(north)")
            }
        }
    }

    /// As at a gate that is a node.
    func testAGateAcrossTheGapIsNotLinkedOver() {
        let network = laid(
            [[(0, 0), (0, -60)], [(-50, 3), (50, 3)]],
            obstacles: [(.barrier, "kerb", [(-3, 2), (3, 2)]), (.barrier, "gate", [(-2, 1), (2, 1)])]
        )
        XCTAssertEqual(plan(network, bridging: true).counts, [.stopped("gate"): 1])
    }

    /// The end is 1 cm south of the corner of the fence, and a border of cells is between.
    func testAFenceOverTheBorderOfACellShutsToo() {
        for step in 1...10 {
            let lat = 45 + RoadGrid.cellDegrees * Double(step), end = lat - 1e-7
            let network = network(
                [
                    Line(id: 1, points: [(end, 33.0002), (end - 0.001, 33.0002)]),
                    Line(id: 2, points: [(end + 3 * metre, 33), (end + 3 * metre, 33.001)])
                ],
                obstacles: [
                    Obstacle(kind: .fence, word: "fence", points: [(lat, 33.0001), (lat, 33.0002), (lat, 33.0003)])
                ]
            )
            XCTAssertEqual(plan(network).counts, [.stopped("fence"): 1], "\(step)")
        }
    }

    /// 3 m long, from the end of a path to the end of the next. A ladder has no route over it.
    func testAPierBetweenTheEndsJoinsThemAndALadderDoesNot() {
        let roads = [[(-60.0, 0.0), (0, 0)], [(3, 0), (60, 0)]]
        XCTAssertEqual(plan(laid(roads)).merges.count, 1)
        var pier = laid(roads, routes: [[(0, 0), (3, 0)]])
        pier.refs[4...5] = [2, 3]
        pier.followerRefs = [2, 3]
        XCTAssertEqual(plan(pier).counts, [.alreadyJoined: 2])
        var ladder = laid(roads)
        ladder.followerRefs = [2, 3]
        ladder.followerStart = [0, 2]
        XCTAssertEqual(plan(ladder).counts[.joined], 1)
    }

    /// The nodes of the ladder are all merged.
    func testALadderIsNotFolded() {
        var network = laid([[(-60, 0), (0, 0)], [(3, 0), (60, 0)]])
        network.followerRefs = [2, 3]
        network.followerStart = [0, 2]
        let result = plan(network)
        XCTAssertTrue(result.merges.isEmpty)
        XCTAssertEqual(result.counts[.joined], 1, "it is put into the path")
    }

    /// 2 paths end at its edge, 3 m apart. Merged, they would bend it.
    func testAPlatformJoinsTheWaysThatEndOnIt() {
        let roads = [[(-60.0, 0.0), (0, 0)], [(-60, 3), (0, 3)]]
        XCTAssertEqual(plan(laid(roads)).merges.count, 1)
        var network = laid(roads, routes: [[(0, 0), (0, 3), (70, 3), (70, 0), (0, 0)]])
        network.refs[4...] = [2, 4, 90, 91, 2]
        network.followerRefs = [2, 4, 90, 91, 2]
        XCTAssertEqual(plan(network).counts, [.alreadyJoined: 4])
    }

    /// The path goes on over the pier, which has no node of the path. A road goes first.
    func testARoadIsPutIntoThePierItEndsOn() {
        let path = [(-60.0, 0.0), (0, 0)], pier = [(0.5, -20.0), (0.5, 20)]
        let result = plan(laid([path], routes: [pier]))
        XCTAssertEqual(result.counts, [.joined: 1])
        XCTAssertEqual(result.inserts[1]?.map(\.node), [2])
        XCTAssertEqual(plan(laid([path], routes: [[(1.1, -20), (1.1, 20)]])).counts, [:])
        let both = plan(laid([path, [(3, -20), (3, 20)]], routes: [pier]))
        XCTAssertEqual(both.inserts[1]?.map(\.node), [2])
        XCTAssertNil(both.inserts[2], "both")
    }

    /// 0.8 m wide. Each of the 2 ends has the gap.
    func testAnObstacleInANarrowGapIsBridgedOnce() {
        for (other, what) in [((0.8, 0.0), "end to end"), ((0.8, -0.4), "past each other")] {
            let network = laid(
                [[(-60, 0), (0, 0)], [other, (other.0 + 60, other.1)]],
                obstacles: [(.barrier, "kerb", [(0.4, -5), (0.4, 5)])]
            )
            XCTAssertEqual(plan(network, bridging: true).bridges.count, 1, what)
        }
    }

    /// The fence ends 7 mm from the middle of the 2, and is on neither side of the gap.
    func test2EndsDoNotMeetBesideAFence() {
        let roads = [[(-60.0, 0.0), (0, 0)], [(2, -2), (2, 60)]]
        let fence = [(0.995, -1.005), (-1, -3)]
        XCTAssertTrue(plan(laid(roads, obstacles: [(.fence, "fence", fence)])).merges.isEmpty)
    }

    /// The gap is on level ground, and the middle of the 2 ends is up a cliff.
    func test2EndsDoNotMeetOnACliff() throws {
        let folder = try scratchFolder(), east = metre / cos(44.5 * .pi / 180)
        try HGTFixture.rowConstant(at: folder.appendingPathComponent("N44E033.hgt")) { $0 < 1800 ? 300 : 0 }
        let network = network([
            Line(id: 1, points: [(44.5, 33.499), (44.5, 33.5)]),
            Line(id: 2, points: [(44.5 + 3.5 * metre, 33.5 + 2.2 * east), (44.499, 33.5 + 2.2 * east)])
        ])
        XCTAssertEqual(plan(network).merges.count, 1)
        XCTAssertTrue(plan(network, over: Terrain(directory: folder)).merges.isEmpty)
    }
}
