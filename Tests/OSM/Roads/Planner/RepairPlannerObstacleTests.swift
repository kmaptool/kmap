import XCTest

@testable import kmap

/// What is in the way of a join.
final class RepairPlannerObstacleTests: RepairPlannerTestCase {
    func testAFenceBetweenTheEndsStopsTheRepair() {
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
                        points: [(45 + 1 * metre, 33.0005), (45 + 1 * metre, 33.0015)]
                    )
                ]
            )
        )
        XCTAssertEqual(result.counts[.stopped("fence")], 1)
        XCTAssertNil(result.counts[.joined])
    }

    /// A crossing of a railway is mapped as a node of both.
    func testARailwayBetweenTheEndsStopsTheRepair() {
        let roads = [[(0.0, 0.0), (0, 60)], [(-60, -3), (60, -3)]]
        for (y, verdict) in [(-1.0, RepairVerdict.stopped("railway")), (-6.0, .joined)] {
            let rails = [(ObstacleKind.railway, "railway", [(-30.0, y), (30.0, y)])]
            XCTAssertEqual(plan(laid(roads, obstacles: rails)).counts, [verdict: 1])
        }
    }

    /// A cutting has only a layer, a bridge has a tag.
    func testARailwayInACuttingStopsTheRepairAndABridgeDoesNot() {
        for (layer, bridge, verdict) in [
            ("-1", "no", RepairVerdict.stopped("railway")), ("1", "yes", .joined)
        ] {
            var network = laid(
                [[(0, 0), (0, 60)], [(-60, -3), (60, -3)]],
                obstacles: [(.railway, "railway", [(-30, -1), (30, -1)])]
            )
            network.obstacleLevel = [RoadLevel.of(layer: layer, bridge: bridge, tunnel: "no")]
            XCTAssertEqual(plan(network).counts, [verdict: 1], layer)
        }
    }

    /// The node of a level crossing stays on the rails.
    func testAnEndOnARailwayStaysOnIt() {
        let result = plan(
            laid(
                [[(0, 0), (0, 60)], [(-60, -3), (60, -3)]],
                obstacles: [(.railway, "railway", [(-30, 0), (0, 0), (30, 0)])]
            )
        )
        XCTAssertEqual(result.counts, [.extended("railway"): 1])
        XCTAssertTrue(result.moves.isEmpty)
    }

    /// A roof over the road, or a culvert under it.
    func testAnObstacleOfAnotherLevelIsNotInTheWay() {
        for (level, isInTheWay) in [(0, true), (RoadLevel.of(layer: "1", bridge: "no", tunnel: "no"), false)] {
            var network = laid(
                [[(0, 0), (0, 60)], [(-60, -2), (60, -2)]],
                obstacles: [(.building, "building", [(-30, -1), (30, -1)])]
            )
            network.obstacleLevel = [level]
            XCTAssertEqual(plan(network).counts, [isInTheWay ? .stopped("building") : .joined: 1])
        }
    }

    /// The fence is beside the path, 5 m before its end. The path to the landing would cross it.
    func testARoadThatWouldSwingOverAFenceIsLengthened() {
        let fence = [(ObstacleKind.fence, "fence", [(1.0, -5.0), (3, -5)])]
        for other in [[(-30.0, 35.0), (35, -30)], [(3, 3), (60, 70)]] {
            let roads = [[(0.0, -60.0), (0, 0)], other]
            XCTAssertEqual(plan(laid(roads)).counts[.joined], 1, "\(other)")
            let result = plan(laid(roads, obstacles: fence))
            XCTAssertEqual(result.counts[.extended("fence")], 1, "\(other): \(result.counts)")
            XCTAssertTrue(result.moves.isEmpty)
            XCTAssertTrue(result.merges.isEmpty)
        }
    }

    /// The path swings all along its last segment, less and less.
    func testAFenceFarBackOnTheLastSegmentHoldsTheEndToo() {
        let roads = [[(0.0, -300.0), (0, 0)], [(-30, 35), (35, -30)]]
        for back in [-20.0, -90, -150, -240] {
            let fence = [(ObstacleKind.fence, "fence", [(0.2, back), (3.0, back)])]
            let result = plan(laid(roads, obstacles: fence))
            XCTAssertEqual(result.counts, [.extended("fence"): 1], "\(back)")
        }
    }

    /// The path crosses the west side of the fence anyway, and would cross the arm too.
    func testAFenceCrossedOnceIsNotCrossedAgain() {
        let network = laid(
            [[(0, -60), (0, 0)], [(-30, 35), (35, -30)]],
            obstacles: [(.fence, "fence", [(-9, -40), (9, -40), (9, -5), (1, -5)])]
        )
        XCTAssertEqual(plan(network).counts, [.extended("fence"): 1])
    }

    /// Merged with the third road, it would swing the new stretch over the fence.
    func testANodeThatARoadIsLengthenedToStays() {
        let kerb = (ObstacleKind.barrier, "kerb", [(0.0, 20.0), (0, 0), (0, -20)])
        let fence = (ObstacleKind.fence, "fence", [(2.0, -0.3), (2, -8)])
        // The node or the third road has the other as the nearest.
        for (node, third) in [(3.0, (5.0, -2.2)), (2.9, (5.2, -2.3))] {
            let roads = [[(-50.0, 0.0), (0.0, 0.0)], [(node, 0.0), (60.0, 40.0)], [third, (80.0, -30.0)]]
            let net = laid(roads, obstacles: [kerb, fence])
            let result = plan(net)
            XCTAssertEqual(result.inserts[0]?.map(\.node), [net.refs[2]])
            let stands = result.moves[net.refs[2]].map(metres) ?? (east: node, north: 0)
            XCTAssertEqual(stands.east, node, accuracy: 0.01)
            XCTAssertEqual(stands.north, 0, accuracy: 0.01)
            XCTAssertNil(result.merges[net.refs[2]])
        }
    }

    /// Far north a cell of the grid is narrow, and the road moves over several.
    func testABuildingInTheMiddleOfAWideSwingHoldsTheEnd() {
        for lat in [45.0, 60, 70, 82] {
            for shift in stride(from: 0.0, to: 0.0005, by: 0.0001) {
                func at(_ east: Double, _ north: Double) -> (lat: Double, lon: Double) {
                    (lat + north * metre, 30 + shift + east * metre / cos(lat * .pi / 180))
                }
                let roads = [[at(0, -600), at(0, 0)], [at(71.6, -56.7), at(2.4, 91.3)]]
                for east in [8.0, 17, 27] {
                    let house = [at(east, -3), at(east + 1.5, -3), at(east + 1.5, -1.5), at(east, -1.5), at(east, -3)]
                    let net = network(
                        roads.enumerated().map { Line(id: Int64($0 + 1), points: $1) },
                        obstacles: [Obstacle(kind: .building, word: "building", points: house)]
                    )
                    let counts = plan(net, limit: 50).counts
                    XCTAssertEqual(counts[.extended("building")], 1, "\(lat) \(shift) \(east): \(counts)")
                }
            }
        }
    }

    /// The end of the third road is within reach of the node of the other 2, and not of their ends.
    func testARoadWithNothingInReachIsJudgedToo() {
        let roads = [[(-60.0, -5.0), (0, -2.45)], [(-60.0, 5.0), (0, 2.45)], [(4.5, 60.0), (4.5, 0)]]
        XCTAssertEqual(plan(laid(roads)).merges.count, 2)
        let result = plan(laid(roads, obstacles: [(.fence, "fence", [(2, 10), (3.5, 10)])]))
        XCTAssertEqual(result.merges.count, 1)
    }

    /// The other road crosses the fence, and its end would come back over it.
    func testAnEndIsNotTakenOverAFence() {
        let roads = [[(-60.0, 0.0), (0, 0)], [(2, -3), (2.3, 60)]]
        XCTAssertEqual(plan(laid(roads)).merges.count, 1)
        let result = plan(laid(roads, obstacles: [(.fence, "fence", [(1.2, -2.3), (3, -2)])]))
        XCTAssertTrue(result.merges.isEmpty)
        XCTAssertEqual(result.counts[.joined], 1)
    }

    /// The fence is off the path that either end alone would make.
    func testARoadIsJudgedWithItsOtherEndMoved() {
        let roads = [[(0.0, -60.0), (0, 0)], [(-30, 35), (20, -15)], [(-30, -95), (20, -45)]]
        XCTAssertEqual(plan(laid(roads)).counts, [.joined: 2])
        let fence = [(ObstacleKind.fence, "fence", [(1.9, -30.0), (3.0, -30.0)])]
        XCTAssertEqual(plan(laid(roads, obstacles: fence)).counts, [.joined: 1, .extended("fence"): 1])
    }

    /// The first 2 ends are 3 cm apart and become 1 node. The third one comes to it, where halfway
    /// between them the second road would cross the fence.
    func testARoadMergedInItsPlaceIsNotSwungOverAFenceEither() {
        let roads = [[(-100.0, 0.0), (0, 0)], [(0, 0.03), (60, 30)], [(0, -4.6), (10, -100)]]
        let free = plan(laid(roads))
        XCTAssertNotNil(free.moves[free.standing(2)])
        let result = plan(laid(roads, obstacles: [(.fence, "fence", [(6, 2), (40, -2)])]))
        XCTAssertEqual(result.standing(3), 2)
        XCTAssertEqual(Array(result.moves.keys), [5])
        XCTAssertEqual(result.counts, [.joined: 2, .sameNode: 1])
    }

    /// 4 ends are 1 node by the time the fifth one comes.
    func testNorAreRoadsMergedOneAfterTheOther() {
        let starts = [[(0.0, 0.03), (60.0, 30.0)], [(-0.03, 0), (-100, 0)], [(-0.02, 0.02), (-90, 60)]]
        for order in [[0, 1, 2], [1, 0, 2], [2, 1, 0], [1, 2, 0]] {
            let roads = order.map { starts[$0] } + [[(0, -4.6), (10, -100)]]
            let network = laid(roads, obstacles: [(.fence, "fence", [(6, 2), (40, -2)])])
            let result = plan(network), start = Int64(order.firstIndex(of: 0)! * 2 + 1)
            XCTAssertNil(result.moves[result.standing(start)], "\(order) \(result.counts)")
        }
    }

    /// Of 2 roads on a bridge, by a fence on the bridge or under it.
    func testARoadSwingsOverWhatIsOnAnotherLevel() {
        for (level, count) in [(Int32(1), RepairVerdict.extended("fence")), (0, .joined)] {
            var network = laid(
                [[(0, -60), (0, 0)], [(-30, 35), (35, -30)]],
                obstacles: [(.fence, "fence", [(1, -5), (3, -5)])]
            )
            network.level = [1, 1]
            network.obstacleLevel = [level]
            XCTAssertEqual(plan(network).counts, [count: 1], "\(level)")
        }
    }

    /// The road would be on the other side of it.
    func testAnObstacleWithinTheSwingHoldsTheEnd() {
        let roads = [[(60.0, -60.0), (0, 0)], [(-60, 4.5), (60, 4.5)]]
        XCTAssertEqual(plan(laid(roads)).counts, [.joined: 1])
        let shed = [(4.0, -3.6), (6.3, -3.6), (6.3, -2.6), (4, -2.6), (4, -3.6)]
        for (kind, word, line) in [
            (ObstacleKind.building, "building", shed), (.fence, "fence", [(4, -3), (12, -10)])
        ] {
            let result = plan(laid(roads, obstacles: [(kind, word, line)]))
            XCTAssertEqual(result.counts, [.extended(word): 1])
        }
    }

    /// The corner touches the road before, or is 10 cm off it.
    func testARoadThatTouchesACornerIsNotMovedIntoTheBuilding() {
        for north in [0.01, 0.1] {
            let house = [(20.0, north), (30.0, 10.0), (10.0, 10.0), (20.0, north)]
            let network = laid(
                [[(100, 0), (0, 0)], [(0, 4.5), (-60, 60)]],
                obstacles: [(.building, "building", house)]
            )
            XCTAssertEqual(plan(network).counts[.extended("building")], 1, "\(north)")
        }
    }

    /// The end of the second road is merged with the first one, away from the river and nearer to
    /// the fence.
    func testALinkIsMeasuredFromWhereTheEndIsNow() {
        let roads = [[(4.0, 2.2), (30, 60)], [(0, 0), (-60, 20)], [(-60, -3), (60, -3)]]
        let river = (ObstacleKind.water, "river", [(-1.0, -1.0), (0.5, -1)])
        let fenced = laid(roads, obstacles: [river, (.fence, "fence", [(1, -0.5), (10, -0.5)])])
        XCTAssertTrue(plan(fenced, bridging: true).bridges.isEmpty)
        let open = plan(laid(roads, obstacles: [river]), bridging: true)
        XCTAssertTrue(open.bridges.isEmpty, "the river is not on the way")
        let wide = (ObstacleKind.water, "river", [(-9.0, -1.0), (9, -1)])
        let bridged = plan(laid(roads, obstacles: [wide]), bridging: true)
        XCTAssertEqual(bridged.bridges.first?.length ?? 0, 4.1, accuracy: 0.05)
    }

    /// Way 2 is merged with way 1 first, and has a fence on its way to way 3.
    func testAnEndMovedBeforeIsNotLengthened() {
        let network = laid(
            [[(-60, 0), (-3, 0)], [(0, 0), (0, 60)], [(-60, -62.5), (60, 57.5)]],
            obstacles: [(.fence, "fence", [(0.3, 30), (3, 30)])]
        )
        XCTAssertEqual(plan(network).counts, [.joined: 1, .wouldPull: 1])
    }

    /// It is the node of a fence, or on it between 2 nodes. The other end lands beside it.
    func testAnEndOnAFenceIsNotMergedAway() {
        let roads = [[(-60.0, 0.5), (0, 0.5)], [(3, 0), (3, 60)]]
        XCTAssertEqual(plan(laid(roads)).merges.count, 1)
        for west in [2.0, 3] {
            let result = plan(laid(roads, obstacles: [(.fence, "fence", [(west, 0), (10, 0)])]))
            XCTAssertTrue(result.merges.isEmpty, "\(west)")
            XCTAssertEqual(result.counts[.joined], 1, "\(west)")
        }
    }

    /// It crossed the fence before, as a road without a mapped gate does.
    func testAFenceThatARoadCrossesAnywayDoesNotHoldItsEnd() {
        let network = laid(
            [[(0, -60), (0, 0)], [(-30, 35), (35, -30)]],
            obstacles: [(.fence, "fence", [(-9, -5), (9, -5)])]
        )
        XCTAssertEqual(plan(network).counts, [.joined: 1])
    }

    func testABuildingBetweenTheEndsStopsTheRepair() {
        let result = plan(
            network(
                [
                    Line(id: 10, points: [(45, 33), (45, 33.002)]),
                    Line(id: 11, points: [(45 + 2 * metre, 33.001), (45 + 0.002, 33.001)])
                ],
                obstacles: [
                    Obstacle(
                        kind: .building,
                        word: "building",
                        points: [(45 + 1 * metre, 33.0005), (45 + 1 * metre, 33.0015)]
                    )
                ]
            )
        )
        XCTAssertEqual(result.counts[.stopped("building")], 1)
    }

    func testACrossableObstacleStopsTheRepairWhenBridgingIsOff() {
        // Without bridging the map cannot show the obstacle, so the gap stays.
        let result = plan(
            network(
                [
                    Line(id: 10, points: [(45, 33), (45, 33.002)]),
                    Line(id: 11, points: [(45 + 2 * metre, 33.001), (45 + 0.002, 33.001)])
                ],
                obstacles: [
                    Obstacle(
                        kind: .barrier,
                        word: "kerb",
                        points: [(45 + 1 * metre, 33.0005), (45 + 1 * metre, 33.0015)]
                    )
                ]
            )
        )
        XCTAssertEqual(result.counts[.stopped("kerb")], 1)
    }

    func testACrossableObstacleIsBridgedWhenBridgingIsOn() {
        // A link of its own, named after what it crosses.
        let result = plan(
            network(
                [
                    Line(id: 10, points: [(45, 33), (45, 33.002)]),
                    Line(id: 11, points: [(45 + 2 * metre, 33.001), (45 + 0.002, 33.001)])
                ],
                obstacles: [
                    Obstacle(
                        kind: .barrier,
                        word: "kerb",
                        points: [(45 + 1 * metre, 33.0005), (45 + 1 * metre, 33.0015)]
                    )
                ]
            ),
            bridging: true
        )
        XCTAssertEqual(result.counts[.bridged("kerb")], 1)
        XCTAssertEqual(result.bridges.count, 1)
        XCTAssertEqual(result.bridges.first?.word, "kerb")
    }

    func testSomethingTooHighToClimbIsNotBridged() {
        let result = plan(
            network(
                [
                    Line(id: 10, points: [(45, 33), (45, 33.002)]),
                    Line(id: 11, points: [(45 + 2 * metre, 33.001), (45 + 0.002, 33.001)])
                ],
                obstacles: [
                    Obstacle(
                        kind: .barrier,
                        word: "retaining_wall",
                        height: 3,
                        points: [(45 + 1 * metre, 33.0005), (45 + 1 * metre, 33.0015)]
                    )
                ]
            ),
            bridging: true
        )
        XCTAssertEqual(result.counts[.tooHigh("retaining_wall")], 1)
        XCTAssertTrue(result.bridges.isEmpty)
    }

    /// A track that ends at a gate in a fence: private ground is behind it. Whichever way the fence
    /// was drawn.
    func testAnEndOnAFenceIsShutOutWhicheverWayTheFenceRuns() {
        let gate = (lat: 45 + 2 * metre, lon: 33.001)
        for points in [
            [(lat: gate.lat, lon: 33.0005), gate, (lat: gate.lat, lon: 33.0015)],
            [(lat: gate.lat, lon: 33.0015), gate, (lat: gate.lat, lon: 33.0005)]
        ] {
            let result = plan(
                network(
                    [
                        Line(id: 10, points: [(45, 33), (45, 33.002)]),
                        Line(id: 11, points: [gate, (45 + 0.002, 33.001)])
                    ],
                    obstacles: [Obstacle(kind: .fence, word: "fence", points: points)]
                )
            )
            XCTAssertEqual(result.counts[.stopped("fence")], 1, "\(points)")
            XCTAssertTrue(result.moves.isEmpty, "the gate stays where it is")
        }
    }

    /// A footway that ends at a door. A node of both is where they meet, whatever layer the
    /// building has.
    func testAnEndAtADoorIsShutOut() {
        for (gap, layer) in [(2.0, "0"), (2, "1"), (0.6, "1"), (0.6, "-1")] {
            let door = (lat: 45 + gap * metre, lon: 33.001)
            let result = plan(
                network(
                    [
                        Line(id: 10, points: [(45, 33), (45, 33.002)]),
                        Line(id: 11, points: [door, (45 + 0.002, 33.001)])
                    ],
                    obstacles: [
                        Obstacle(
                            kind: .building,
                            word: "building",
                            level: RoadLevel.of(layer: layer, bridge: "no", tunnel: "no"),
                            points: [
                                (door.lat, 33.0005), door, (door.lat, 33.0015), (45.01, 33.0015), (45.01, 33.0005),
                                (door.lat, 33.0005)
                            ]
                        )
                    ]
                )
            )
            XCTAssertEqual(result.counts, [.stopped("building"): 1], "\(gap) \(layer)")
        }
    }

    /// A passage through a building meets its wall, and an end there is joined.
    func testAPassageThroughABuildingIsJoinedAtItsWall() {
        let mouth = (lat: 45 + 0.8 * metre, lon: 33.001)
        var net = network(
            [
                Line(id: 10, points: [(45, 33), (45, 33.002)]),
                Line(id: 11, points: [mouth, (45 + 0.002, 33.001)])
            ],
            obstacles: [
                Obstacle(
                    kind: .building,
                    word: "building",
                    points: [
                        (mouth.lat, 33.0005), mouth, (mouth.lat, 33.0015), (45.01, 33.0015), (45.01, 33.0005),
                        (mouth.lat, 33.0005)
                    ]
                )
            ]
        )
        net.passages = [11]
        XCTAssertEqual(plan(net).counts[.joined], 1)
    }

    func testAnEndOnAGateDrawnAsALineIsShutOut() {
        let gate = (lat: 45 + 2 * metre, lon: 33.001)
        let result = plan(
            network(
                [
                    Line(id: 10, points: [(45, 33), (45, 33.002)]),
                    Line(id: 11, points: [gate, (45 + 0.002, 33.001)])
                ],
                obstacles: [Obstacle(kind: .barrier, word: "gate", points: [(gate.lat, 33.0008), gate])]
            )
        )
        XCTAssertEqual(result.counts[.stopped("gate")], 1)
    }

    /// A fence that only starts at the end of a track does not shut it.
    func testAFenceEndingAtAnEndIsNoGate() {
        // Less than the device shows.
        let end = (lat: 45 + 0.8 * metre, lon: 33.001)
        let result = plan(
            network(
                [
                    Line(id: 10, points: [(45, 33), (45, 33.002)]),
                    Line(id: 11, points: [end, (45 + 0.002, 33.001)])
                ],
                obstacles: [Obstacle(kind: .fence, word: "fence", points: [end, (end.lat + 0.001, 33.0)])]
            )
        )
        XCTAssertEqual(result.counts[.joined], 1)
    }

    /// 2 fences that meet at the end of a track frame a gate.
    func testTwoFencesMeetingAtAnEndAreAGate() {
        let end = (lat: 45 + 2 * metre, lon: 33.001)
        let result = plan(
            network(
                [
                    Line(id: 10, points: [(45, 33), (45, 33.002)]),
                    Line(id: 11, points: [end, (45 + 0.002, 33.001)])
                ],
                obstacles: [
                    Obstacle(kind: .fence, word: "fence", points: [(end.lat, 33.0005), end]),
                    Obstacle(kind: .fence, word: "fence", points: [end, (end.lat, 33.0015)])
                ]
            )
        )
        XCTAssertEqual(result.counts[.stopped("fence")], 1)
    }

    /// It lands on the passage at the wall.
    func testAStreetIsJoinedToAPassageAtItsMouth() {
        let mouth = (lat: 45 + 0.8 * metre, lon: 33.001)
        var net = network(
            [
                Line(id: 20, points: [(45 - 0.002, 33.001), (45, 33.001)]),
                Line(id: 11, points: [mouth, (45 + 0.0005, 33.001)]),
                Line(id: 12, points: [(mouth.lat, 33.0005), mouth])
            ],
            obstacles: [
                Obstacle(
                    kind: .building,
                    word: "building",
                    points: [
                        (mouth.lat, 33.0005), mouth, (mouth.lat, 33.0015), (45.01, 33.0015), (45.01, 33.0005),
                        (mouth.lat, 33.0005)
                    ]
                )
            ]
        )
        // The last node of the sidewalk is the first of the passage, so the mouth is no loose end.
        net.refs[5] = net.refs[2]
        net.passages = [11]
        XCTAssertEqual(plan(net).counts[.joined], 1)
    }

    /// The end lands on a bend of the road, so the node of the road is used.
    func testALengthenedEndLandingOnAVertexTakesThatNode() throws {
        let end = (lat: 45 + 3 * metre, lon: 33.001)
        let net = network(
            [
                Line(id: 10, points: [(45, 33), (45, 33.001), (45 - 0.001, 33.002)]),
                Line(id: 11, points: [end, (45 + 0.002, 33.001)])
            ],
            obstacles: [Obstacle(kind: .barrier, word: "kerb", points: [(end.lat, 33.0005), end, (end.lat, 33.0015)])]
        )
        let result = plan(net)
        XCTAssertEqual(result.counts[.extended("kerb")], 1)
        XCTAssertTrue(result.landings.isEmpty)
        XCTAssertEqual(result.inserts[1]?.first?.node, net.refs[1])
        XCTAssertNil(result.inserts[0])
    }

    /// With a passage beside it or not.
    func testAnEndOnAGateNodeIsShutOut() {
        var net = network([
            Line(id: 10, points: [(45, 33), (45, 33.002)]),
            Line(id: 11, points: [(45 + 2 * metre, 33.001), (45 + 0.002, 33.001)])
        ])
        net.gates = [net.refs[2]]
        net.passages = [10, 11]
        XCTAssertEqual(plan(net).counts[.stopped("gate")], 1)
    }

    /// Another end is not merged into it.
    func testAGateNodeIsNoPartnerToMergeWith() {
        var net = network([
            Line(id: 10, points: [(45, 33), (45, 33.001)]),
            Line(id: 11, points: [(45, 33.001 + 3 * metre), (45, 33.003)])
        ])
        net.gates = [net.refs[1]]
        let result = plan(net)
        XCTAssertFalse(result.merges.keys.contains(net.refs[1]), "\(result.merges)")
        XCTAssertFalse(result.merges.values.contains(net.refs[1]), "\(result.merges)")
    }

    /// The other end lands on its road, 3 m from it.
    func testAGateNodeNearTheLandingIsNoPartnerEither() {
        var net = laid([[(0, 60), (0, 2.5)], [(3, 0), (-60, 0)]])
        XCTAssertEqual(plan(net).merges.count, 1)
        net.gates = [net.refs[2]]
        let result = plan(net)
        XCTAssertTrue(result.merges.isEmpty)
        XCTAssertEqual(result.counts, [.joined: 1, .stopped("gate"): 1])
    }

    /// The sign has what is mapped there.
    func testAKerbOnASteepFaceIsAKerb() throws {
        let folder = try scratchFolder()
        try HGTFixture.rowConstant(at: folder.appendingPathComponent("N44E033.hgt")) { $0 < 1801 ? 80 : 0 }
        let south = 44.5 - 0.5 / Double(HGTFixture.side - 1)
        let net = network(
            [
                Line(id: 10, points: [(south, 33.5), (south, 33.502)]),
                Line(id: 11, points: [(south + 3 * metre, 33.501), (south + 0.002, 33.501)])
            ],
            obstacles: [
                Obstacle(
                    kind: .barrier,
                    word: "kerb",
                    points: [(south + 1 * metre, 33.5005), (south + 1 * metre, 33.5015)]
                )
            ]
        )
        for (obstacles, word) in [(true, "kerb"), (false, "face")] {
            var net = net
            if !obstacles { net.obstacleKind = []; net.obstacleStart = [0] }
            let result = plan(net, bridging: true, over: Terrain(directory: folder))
            XCTAssertEqual(result.counts, [.bridged(word): 1])
            XCTAssertEqual(plan(net, over: Terrain(directory: folder)).counts, [.stopped(word): 1], "no links")
        }
    }

    /// A passage opens the wall it goes through, not a fence.
    func testAPassageDoesNotOpenAGate() {
        let gate = (lat: 45 + 2 * metre, lon: 33.001)
        var net = network(
            [
                Line(id: 10, points: [(45, 33), (45, 33.002)]),
                Line(id: 11, points: [gate, (45 + 0.002, 33.001)])
            ],
            obstacles: [
                Obstacle(kind: .fence, word: "fence", points: [(gate.lat, 33.0005), gate, (gate.lat, 33.0015)])
            ]
        )
        net.passages = [10]
        XCTAssertEqual(plan(net).counts[.stopped("fence")], 1)
    }

    /// The end is a node of the kerb too: it stays, and the footway is lengthened to the road.
    func testAnEndOnAKerbIsNotDragged() throws {
        let end = (lat: 45 + 2 * metre, lon: 33.001)
        let net = network(
            [
                Line(id: 10, points: [(45, 33), (45, 33.002)]),
                Line(id: 11, points: [end, (45 + 0.002, 33.001)])
            ],
            obstacles: [Obstacle(kind: .barrier, word: "kerb", points: [(end.lat, 33.0005), end, (end.lat, 33.0015)])]
        )
        let result = plan(net)
        XCTAssertEqual(result.counts[.extended("kerb")], 1)
        XCTAssertTrue(result.moves.isEmpty)
        // The footway gets a new node before its first, and the road gets the same one.
        let node = try XCTUnwrap(result.landings.first?.node)
        XCTAssertEqual(result.inserts[1]?.first?.node, node)
        XCTAssertEqual(result.inserts[1]?.first?.place, .before)
        XCTAssertEqual(result.inserts[0]?.first?.node, node)
    }

    func testNothingIsJoinedOntoADeadEnd() {
        var net = network([
            Line(id: 10, points: [(45, 33.001 + 2 * metre), (45, 33.003)]),
            Line(id: 11, points: [(45, 33), (45, 33.001)])
        ])
        // The end of way 11, node 4, is the dead end. The start of way 10 is near it.
        net.noExit = [net.refs[3]]
        let result = plan(net)
        XCTAssertNil(result.counts[.joined], "\(result.counts)")
        XCTAssertEqual(result.counts[.deadEnd], 1)
    }

    /// The corner of the fence is between the ends of the link.
    func testAFenceCornerOnTheLinkStopsTheRepair() {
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
                        points: [(45 + 1 * metre, 33.0005), (45 + 1 * metre, 33.001), (45 + 1 * metre, 33.0015)]
                    )
                ]
            )
        )
        XCTAssertEqual(result.counts[.stopped("fence")], 1)
    }

    /// A kerb listed before a fence does not open the fence: the strictest obstacle counts.
    func testTheStrictestObstacleDecidesNotTheFirstFound() {
        let result = plan(
            network(
                [
                    Line(id: 10, points: [(45, 33), (45, 33.002)]),
                    Line(id: 11, points: [(45 + 2 * metre, 33.001), (45 + 0.002, 33.001)])
                ],
                obstacles: [
                    Obstacle(
                        kind: .barrier,
                        word: "kerb",
                        points: [(45 + 0.5 * metre, 33.0005), (45 + 0.5 * metre, 33.0015)]
                    ),
                    Obstacle(
                        kind: .barrier,
                        word: "retaining_wall",
                        height: 6,
                        points: [(45 + 1.5 * metre, 33.0005), (45 + 1.5 * metre, 33.0015)]
                    ),
                    Obstacle(
                        kind: .fence,
                        word: "fence",
                        points: [(45 + 1 * metre, 33.0005), (45 + 1 * metre, 33.0015)]
                    )
                ]
            ),
            bridging: true
        )
        XCTAssertEqual(result.counts[.stopped("fence")], 1)
        XCTAssertTrue(result.bridges.isEmpty)

        let wall = plan(
            network(
                [
                    Line(id: 10, points: [(45, 33), (45, 33.002)]),
                    Line(id: 11, points: [(45 + 2 * metre, 33.001), (45 + 0.002, 33.001)])
                ],
                obstacles: [
                    Obstacle(
                        kind: .barrier,
                        word: "kerb",
                        points: [(45 + 0.5 * metre, 33.0005), (45 + 0.5 * metre, 33.0015)]
                    ),
                    Obstacle(
                        kind: .barrier,
                        word: "retaining_wall",
                        height: 6,
                        points: [(45 + 1.5 * metre, 33.0005), (45 + 1.5 * metre, 33.0015)]
                    )
                ]
            ),
            bridging: true
        )
        XCTAssertEqual(wall.counts[.tooHigh("retaining_wall")], 1)
    }

    /// The gate is a way between the ends of 2 roads.
    func testAGateDrawnAcrossTheGapStandsInIt() {
        let result = plan(
            network(
                [
                    Line(id: 10, points: [(45, 33), (45, 33.001)]),
                    Line(id: 11, points: [(45, 33.001 + 2 * metre), (45, 33.003)])
                ],
                obstacles: [Obstacle(kind: .barrier, word: "gate", points: [(45, 33.001), (45, 33.001 + 2 * metre)])]
            )
        )
        // Each end is refused.
        XCTAssertEqual(result.counts[.stopped("gate")], 2)
        XCTAssertTrue(result.merges.isEmpty)
    }

    /// The other end is a gate in a fence, with private ground behind it.
    func testAnEndReachingForAGateInAFenceIsShutOut() {
        let gate = (lat: 45.0, lon: 33.001 + 2 * metre)
        let result = plan(
            network(
                [
                    Line(id: 10, points: [(45, 33), (45, 33.001)]),
                    Line(id: 11, points: [gate, (45, 33.003)])
                ],
                obstacles: [
                    Obstacle(
                        kind: .fence,
                        word: "fence",
                        points: [(45 - 0.001, gate.lon), gate, (45 + 0.001, gate.lon)]
                    )
                ]
            )
        )
        XCTAssertNil(result.counts[.joined])
        XCTAssertTrue(result.merges.isEmpty)
        XCTAssertTrue(result.moves.isEmpty)
    }

    func testAnEndTaggedNoExitIsLeftAlone() {
        var net = shortOfARoad
        net.noExit = [net.refs[2]]
        XCTAssertNil(plan(net).counts[.joined])
        XCTAssertEqual(plan(shortOfARoad).counts[.joined], 1)
    }

    /// A step in the DEM is a height as that of an obstacle: past 2 m the gap stays, with bridging
    /// or without.
    func testADropTheGroundShowsIsRefusedPastTheHeightLimit() throws {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent("drop-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: folder) }
        // 300 m north of 44.5 and 0 south of it: a cliff.
        _ = try HGTFixture.rows(at: folder.appendingPathComponent("N44E033.hgt")) { row in
            [Int16](repeating: row < 1800 ? 300 : 0, count: HGTFixture.side)
        }
        let net = network([
            Line(id: 10, points: [(44.5, 33.5), (44.5, 33.502)]),
            Line(id: 11, points: [(44.5 + 3 * metre, 33.501), (44.5 + 0.002, 33.501)])
        ])
        let result = plan(net, bridging: true, over: Terrain(directory: folder))
        XCTAssertEqual(result.counts[.tooHigh("drop")], 1, "\(result.counts)")
        XCTAssertTrue(result.bridges.isEmpty)
        XCTAssertEqual(plan(net, over: Terrain(directory: folder)).counts, [.stopped("drop"): 1], "no links")
    }

    func testAnObstacleBesideTheGapDoesNotBlockIt() {
        // The obstacle is near the gap, not in it.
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
                        points: [(45 + 1 * metre, 33.0016), (45 + 0.001, 33.0016)]
                    )
                ]
            )
        )
        XCTAssertEqual(result.counts[.joined], 1)
    }

    /// The gate is a node of the other road, away from its ends.
    func testAnEndThatLandsOnAGateNodeIsShutOut() {
        for (away, verdict) in [(0.5, RepairVerdict.stopped("gate")), (3, .joined)] {
            var net = network([
                Line(id: 10, points: [(45, 33), (45, 33.001), (45, 33.002)]),
                Line(id: 11, points: [(45 + 2 * metre, 33.001 + away * metre), (45.002, 33.001 + away * metre)])
            ])
            net.gates = [net.refs[1]]
            XCTAssertEqual(plan(net).counts, [verdict: 1], "\(away)")
        }
    }

    /// It is a node of the kerb too, which would move with it.
    func testAnEndOnAKerbIsNoPartnerToMergeWith() {
        let end = (lat: 45.0, lon: 33.001)
        let lines = [
            Line(id: 10, points: [(45, 33), end]),
            Line(id: 11, points: [(45, 33.001 + 3 * metre), (45, 33.003)])
        ]
        let kerb = Obstacle(kind: .barrier, word: "kerb", points: [(45.0005, 33.001), end, (44.9995, 33.001)])
        XCTAssertEqual(plan(network(lines)).merges.count, 1)
        XCTAssertTrue(plan(network(lines, obstacles: [kerb])).merges.isEmpty)
    }

    /// The end is put into the road there, and the wall keeps its place.
    func testAnEndThatIsANodeOfAnObstacleIsNotMergedHalfway() {
        let end = (lat: 45.0, lon: 33.002)
        let result = plan(
            network(
                [
                    Line(id: 10, points: [(45, 33), end]),
                    Line(id: 11, points: [(45 + 2 * metre, 33.002), (45 + 0.002, 33.002)])
                ],
                obstacles: [Obstacle(kind: .barrier, word: "kerb", points: [end, (45 - 0.001, 33.002)])]
            ),
            bridging: true
        )
        XCTAssertTrue(result.merges.isEmpty)
        XCTAssertNil(result.moves[2])
    }
}
