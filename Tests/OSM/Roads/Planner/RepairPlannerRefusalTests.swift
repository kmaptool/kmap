import XCTest

@testable import kmap

/// Gaps at the limits of a join. One closed wrongly is a road that is not on the ground.
final class RepairPlannerRefusalTests: RepairPlannerTestCase {
    func testAPathUnderABridgeIsNotJoinedToIt() {
        // 1 m apart on the map, but on different levels.
        let result = plan(
            network([
                Line(id: 10, points: [(45, 33), (45, 33.002)], level: 2),
                Line(id: 11, points: [(45 + 1 * metre, 33.001), (45 + 0.002, 33.001)], level: 0)
            ])
        )
        XCTAssertTrue(result.inserts.isEmpty)
        XCTAssertTrue(result.merges.isEmpty)
    }

    func testATunnelIsNotJoinedToTheRoadAboveIt() {
        let result = plan(
            network([
                Line(id: 10, points: [(45, 33), (45, 33.002)], level: 0),
                Line(id: 11, points: [(45 + 1 * metre, 33.001), (45 + 0.002, 33.001)], level: 1)
            ])
        )
        XCTAssertTrue(result.inserts.isEmpty)
        XCTAssertTrue(result.merges.isEmpty)
    }

    func testARiverBetweenTheEndsStopsTheRepair() {
        let result = plan(
            network(
                [
                    Line(id: 10, points: [(45, 33), (45, 33.002)]),
                    Line(id: 11, points: [(45 + 3 * metre, 33.001), (45 + 0.002, 33.001)])
                ],
                obstacles: [
                    Obstacle(
                        kind: .water,
                        word: "river",
                        points: [(45 + 1.5 * metre, 33.0005), (45 + 1.5 * metre, 33.0015)]
                    )
                ]
            )
        )
        XCTAssertEqual(result.counts[.stopped("river")], 1)
    }

    func testACliffBetweenTheEndsStopsTheRepair() {
        let result = plan(
            network(
                [
                    Line(id: 10, points: [(45, 33), (45, 33.002)]),
                    Line(id: 11, points: [(45 + 3 * metre, 33.001), (45 + 0.002, 33.001)])
                ],
                obstacles: [
                    Obstacle(
                        kind: .cliff,
                        word: "cliff",
                        points: [(45 + 1.5 * metre, 33.0005), (45 + 1.5 * metre, 33.0015)]
                    )
                ]
            )
        )
        XCTAssertEqual(result.counts[.stopped("cliff")], 1)
    }

    func testAFenceWinsOverBridgingBeingOn() {
        // Bridging is only for obstacles that can be crossed, whatever the height.
        let result = plan(
            network(
                [
                    Line(id: 10, points: [(45, 33), (45, 33.002)]),
                    Line(id: 11, points: [(45 + 2 * metre, 33.001), (45 + 0.002, 33.001)])
                ],
                obstacles: [
                    Obstacle(
                        kind: .fence,
                        word: "fence",
                        height: 0.5,
                        points: [(45 + 1 * metre, 33.0005), (45 + 1 * metre, 33.0015)]
                    )
                ]
            ),
            bridging: true
        )
        XCTAssertEqual(result.counts[.stopped("fence")], 1)
        XCTAssertTrue(result.bridges.isEmpty)
    }

    func testAGapJustPastTheLimitIsNotEvenACandidate() {
        let result = plan(
            network([
                Line(id: 10, points: [(45, 33), (45, 33.002)]),
                Line(id: 11, points: [(45 + 5.4 * metre, 33.001), (45 + 0.002, 33.001)])
            ])
        )
        XCTAssertTrue(result.counts.isEmpty)
    }

    func testAGapJustInsideTheLimitIsJoined() {
        let result = plan(
            network([
                Line(id: 10, points: [(45, 33), (45, 33.002)]),
                Line(id: 11, points: [(45 + 4.6 * metre, 33.001), (45 + 0.002, 33.001)])
            ])
        )
        XCTAssertEqual(result.counts[.joined], 1)
    }

    func testAnEndPastTheEndOfAShortLineIsMeasuredToItsCornerNotItsLine() {
        // The nearest place is the last node of the other way. The extension of its line, which
        // leads to this end, does not count.
        let result = plan(
            network([
                Line(id: 10, points: [(45, 33), (45, 33.0002)]),
                Line(id: 11, points: [(45, 33.0004), (45, 33.001)])
            ])
        )
        XCTAssertTrue(result.counts.isEmpty, "\(result.counts)")
    }

    func testTwoEndsInExactlyTheSamePlaceAreJoinedWithoutMovingAnything() {
        // At a distance of 0 the node is still to be shared, and nothing is to be moved.
        let result = plan(
            network([
                Line(id: 10, points: [(45, 33), (45, 33.001)]),
                Line(id: 11, points: [(45, 33.001), (45, 33.002)])
            ])
        )
        XCTAssertEqual(result.counts[.joined], 1)
        XCTAssertTrue(result.moves.isEmpty, "a join at no distance moved a node")
        XCTAssertEqual(result.merges.count, 1)
    }

    func testAnObstacleWayIsNeverTreatedAsARoadToJoin() {
        // An obstacle has no route, so nothing is joined to it.
        let result = plan(
            network(
                [
                    Line(id: 10, points: [(45, 33), (45, 33.002)])
                ],
                obstacles: [
                    Obstacle(
                        kind: .fence,
                        word: "fence",
                        points: [(45 + 1 * metre, 33.002), (45 + 0.002, 33.002)]
                    )
                ]
            )
        )
        XCTAssertTrue(result.counts.isEmpty)
    }

    func testARoundaboutHasNoEndsToRepair() {
        // Its first and last point are 1 node, so neither is loose.
        var net = network([
            Line(
                id: 10,
                points: [
                    (45, 33), (45.0001, 33), (45.0001, 33.0001),
                    (45, 33.0001), (45, 33)
                ]
            ),
            Line(id: 11, points: [(45 + 2 * metre, 33.00005), (45 + 0.002, 33.00005)])
        ])
        net.refs[4] = net.refs[0]
        let result = plan(net)
        XCTAssertNil(result.merges[net.refs[0]])
    }

    func testAWayWithTwoPointsInTheSamePlaceDoesNotConfuseTheGeometry() {
        // A segment of length 0 must not give NaN, which is false in every comparison.
        let result = plan(
            network([
                Line(id: 10, points: [(45, 33), (45, 33), (45, 33.002)]),
                Line(id: 11, points: [(45 + 2 * metre, 33.001), (45 + 0.002, 33.001)])
            ])
        )
        XCTAssertEqual(result.counts[.joined], 1)
    }

    func testAnEndAlreadyMovedIsNotDraggedOffCourseByAThirdLine() {
        // 3 lines meet near 1 point. A node moved by a repair is not moved again.
        var lines: [Line] = []
        lines.append(Line(id: 10, points: [(45, 33), (45, 33.001)]))
        lines.append(Line(id: 11, points: [(45 + 3 * metre, 33.001), (45 + 3 * metre, 33.002)]))
        lines.append(Line(id: 12, points: [(45 - 3 * metre, 33.001), (45 - 3 * metre, 33.002)]))
        let result = plan(network(lines))
        XCTAssertLessThanOrEqual(result.moves.count, 2)
        for (node, _) in result.moves {
            XCTAssertNil(result.merges[node], "a node was both moved and merged away")
        }
    }

    func testNothingIsJoinedWhenTheRadiusIsZero() {
        // A zero radius leaves the roads exactly as OSM has them.
        let result = plan(shortOfARoad, limit: 0)
        XCTAssertTrue(result.counts.isEmpty)
        XCTAssertTrue(result.inserts.isEmpty)
    }

    func testAnEndTouchingTheMiddleOfALineIsInsertedNotMerged() {
        // The nearest point is in the middle of the far line, which gets a new node.
        let result = plan(
            network([
                Line(id: 10, points: [(45, 33), (45, 33.004)]),
                Line(id: 11, points: [(45 + 2 * metre, 33.002), (45 + 0.002, 33.002)])
            ])
        )
        XCTAssertEqual(result.counts[.joined], 1)
        XCTAssertEqual(result.inserts.count, 1)
        XCTAssertTrue(result.merges.isEmpty)
    }

    func testEveryBridgeHasNodesOfItsOwn() {
        let ends = [33.0005, 33.0015]
        let result = plan(
            network(
                [Line(id: 10, points: [(45, 33), (45, 33.002)])]
                    + ends.enumerated().map {
                        Line(id: Int64(11 + $0), points: [(45 + 2 * metre, $1), (45 + 0.002, $1)])
                    },
                obstacles: ends.map {
                    let line = [(45 + 1 * metre, $0 - 0.0002), (45 + 1 * metre, $0 + 0.0002)]
                    return Obstacle(kind: .barrier, word: "kerb", points: line)
                }
            ),
            bridging: true
        )
        XCTAssertEqual(result.bridges.count, 2)
        // The middle of a bridge has the next id.
        XCTAssertEqual(Set(result.bridges.flatMap { [$0.node, $0.node + 1] }).count, 4)
    }
}
