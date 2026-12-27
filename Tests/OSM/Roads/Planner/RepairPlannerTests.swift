import XCTest

@testable import kmap

/// Each verdict by the name it is counted under.
final class RepairPlannerTests: RepairPlannerTestCase {
    // MARK: Joining

    func testAnEndStoppingShortOfALineIsJoinedToIt() {
        let result = plan(shortOfARoad)
        XCTAssertEqual(result.counts[.joined], 1)
        // The end is moved to the line, not the line to the end.
        XCTAssertEqual(result.inserts.count, 1)
        XCTAssertEqual(result.moves.count, 1)
    }

    /// A side road comes `short` metres short of a road, `back` metres before its loose end.
    private func sideRoad(short: Double, back: Double, isFirst: Bool) -> RepairPlan {
        let east = metre / cos(45 * .pi / 180)
        let lines = [
            Line(id: 10, points: [(45, 33), (45, 33.002)]),
            Line(id: 11, points: [(45 + short * metre, 33.002 - back * east), (45.002, 33.002 - back * east)])
        ]
        return plan(network(isFirst ? lines.reversed() : lines), limit: 8)
    }

    /// The other line is not shortened to the end, and the end moves the least.
    func testAnEndNearerToTheLineThanToTheMiddleIsJoinedInItsPlace() {
        for (short, moves) in [(0.0, 0), (0.5, 1), (3, 1)] {
            for isFirst in [true, false] {
                let result = sideRoad(short: short, back: 7, isFirst: isFirst)
                XCTAssertEqual(result.counts[.joined], 1, "\(short) \(isFirst)")
                XCTAssertTrue(result.merges.isEmpty, "\(short) \(isFirst)")
                XCTAssertEqual(result.inserts.count, 1, "\(short) \(isFirst)")
                XCTAssertEqual(result.moves.count, moves, "\(short) \(isFirst)")
            }
        }
    }

    /// Metres east and north of 45, 33.
    private func roads(_ lines: [(Int64, [(Double, Double)])], limit: Double) -> RepairPlan {
        let east = metre / cos(45 * .pi / 180)
        return plan(
            network(
                lines.map { id, points in
                    Line(id: id, points: points.map { (45 + $0.1 * metre, 33 + $0.0 * east) })
                }
            ),
            limit: limit
        )
    }

    /// The end of each road is abreast of the other road, not of its end.
    func testTheOrderOfOverlappingRoadsDoesNotMatter() {
        func far(_ from: Double, _ degrees: Double) -> (Double, Double) {
            (from + 90 * cos(degrees * .pi / 180), 90 * sin(degrees * .pi / 180))
        }
        let a: (Int64, [(Double, Double)]) = (1, [(0, 0), far(0, 20)]), b = (Int64(2), [(4, 0), far(4, 260)])
        for lines in [[a, b], [b, a]] {
            let result = roads(lines, limit: 5)
            XCTAssertTrue(result.merges.isEmpty)
            XCTAssertEqual(result.moves.count, 1)
            XCTAssertEqual(result.decisions.count, 2, "every candidate is decided once")
        }
    }

    /// Both directions of the road that the side road comes to.
    func testTheNearerEndGoesFirstAtEitherEndOfARoad() {
        for main in [[(-90.0, 0.0), (7.0, 0.0)], [(7, 0), (-90, 0)]] {
            for side in [[(0.0, 0.0), (0.0, 90.0)], [(0, 90), (0, 0)]] {
                let result = roads([(1, main), (2, side)], limit: 8)
                XCTAssertTrue(result.merges.isEmpty)
                XCTAssertTrue(result.moves.isEmpty)
                XCTAssertEqual(result.inserts.count, 1)
            }
        }
    }

    /// Both ends lie nearer to the other road than half the way between them.
    func testOf2EndsToBeJoinedInPlaceTheNearerOneIs() throws {
        let a: (Int64, [(Double, Double)]) = (1, [(2, 0), (-90, 0)])
        let b: (Int64, [(Double, Double)]) = (2, [(-2, -0.5), (78, 45.7)])
        for lines in [[a, b], [b, a]] {
            let result = roads(lines, limit: 5)
            XCTAssertEqual(result.counts[.joined], 1)
            let moved = try XCTUnwrap(result.moves.first?.value)
            XCTAssertEqual(result.moves.count, 1)
            XCTAssertEqual((moved.lat - 45) / metre, 0, accuracy: 0.01, "onto way 1")
        }
    }

    /// Both ends of way 2 are loose and in reach.
    func testAnEndIsMergedWithTheNearerEndOfAShortWay() throws {
        let result = roads([(1, [(5, 0), (90, 0)]), (2, [(0, 0), (2, 0)])], limit: 8)
        let moved = try XCTUnwrap(result.moves.first?.value)
        XCTAssertEqual((moved.lon - 33) * cos(45 * .pi / 180) / metre, 3.5, accuracy: 0.01)
    }

    /// Way 2 is on way 3 as mapped, and is merged with way 1 away from it.
    func testAnEndMovedOffALineIsMergedWithItsEnd() {
        let lines: [(Int64, [(Double, Double)])] = [
            (1, [(0.37, 1.88), (3, 60)]), (2, [(0, 0.02), (-60, 3)]), (3, [(-1.5, 0.3), (8.5, -1.7)])
        ]
        XCTAssertEqual(roads(lines, limit: 5).counts[.joined], 2)
    }

    func testAnEndNearerToTheMiddleIsMergedWithTheOther() {
        for (short, back) in [(4.0, 2.0), (0.1, 0.8)] {
            for isFirst in [true, false] {
                let result = sideRoad(short: short, back: back, isFirst: isFirst)
                XCTAssertEqual(result.merges.count, 1, "\(short) \(isFirst)")
                XCTAssertTrue(result.inserts.isEmpty, "\(short) \(isFirst)")
            }
        }
    }

    func testTwoEndsReachingForEachOtherBecomeOneNode() {
        // No line has a new node: the 2 ends are 1.
        let result = plan(
            network([
                Line(id: 10, points: [(45, 33), (45, 33.001)]),
                Line(id: 11, points: [(45, 33.001 + 2 * metre), (45, 33.003)])
            ])
        )
        XCTAssertEqual(result.counts[.joined], 1)
        XCTAssertEqual(result.merges.count, 1)
        XCTAssertTrue(result.inserts.isEmpty)
    }

    func testAnEndAlreadyPutIntoALineIsNotMergedAwayByAThirdLine() {
        // Way 11 ends on way 10 and is put into it without a move. Way 12 ends near that node.
        // Merged into the end of way 12, it would leave way 10 with a node that no other line has.
        let result = plan(
            network([
                Line(id: 10, points: [(45, 33), (45, 33.002)]),
                Line(id: 11, points: [(45 + 0.001, 33.001), (45, 33.001)]),
                Line(id: 12, points: [(45 + 2.5 * metre, 33.001 + 2 * metre), (45 + 0.001, 33.003)])
            ])
        )
        XCTAssertEqual(result.counts[.joined], 2)
        XCTAssertTrue(result.merges.isEmpty, "way 12 is not put into way 10 in its place")
        let inserted = Set(result.inserts.values.flatMap { $0.map(\.node) })
        for (gone, _) in result.merges {
            XCTAssertFalse(inserted.contains(gone), "node \(gone) is inserted into a line and merged away")
        }
    }

    /// 3 ends within centimetres, of which the second is put into a line and reached by the third.
    func testANodePutIntoALineIsNotMergedAway() {
        let result = roads(
            [
                (1, [(-0.03, -0.01), (-31, -85)]), (2, [(0.03, -0.03), (-31, 85)]), (3, [(0.01, 0), (89, -16)])
            ],
            limit: 5
        )
        let inserted = Set(result.inserts.values.flatMap { $0.map(\.node) })
        XCTAssertFalse(inserted.isEmpty)
        XCTAssertTrue(inserted.isDisjoint(with: result.merges.keys))
    }

    func testAnEndAlreadyOnTheLineIsLeftAlone() {
        var net = network([
            Line(id: 10, points: [(45, 33), (45, 33.002)]),
            Line(id: 11, points: [(45, 33.002), (45.001, 33.002)])
        ])
        net.refs[2] = net.refs[1]
        XCTAssertEqual(plan(net).counts, [:])
    }

    // MARK: 1 place

    /// The end is 0.4 m short of the road's own middle, or of its start.
    func testALoopIsClosed() {
        let stem = [(-60.0, 0.0), (0, 0), (60, 0), (60, 40), (0, 40), (0, 0.4)]
        let net = laid([stem]), onItself = plan(net)
        XCTAssertEqual(onItself.counts, [.joined: 1])
        XCTAssertEqual(onItself.inserts[0]?.map(\.node), [net.refs[5]])
        let ring = plan(laid([Array(stem.dropFirst())]))
        XCTAssertEqual(ring.counts, [.joined: 1, .sameNode: 1])
        XCTAssertEqual(ring.merges, [5: 1])
    }

    func testARoadGoesThroughACrossingThatHad2Nodes() {
        let net = laid([[(-60, 0), (0, 0), (60, 0)], [(0, -60), (0, 0), (0, 60)]])
        let found = OnePlaceSearch(network: net, loose: LooseEnds(of: net), limit: 5).find()
        let first = plan(net, onePlace: found)
        XCTAssertEqual(first.merges, [5: 2])
        XCTAssertEqual(first.united, 1)
        // The next region has the crossing too.
        let next = plan(net, earlier: first.changes, onePlace: found)
        XCTAssertEqual(next.merges, [5: 2])
        XCTAssertEqual(next.united, 0)
        // One that has it the other way round.
        let turned = plan(net, earlier: first.changes, onePlace: OnePlace(doubled: [DoubledNode(gone: 2, kept: 5)]))
        XCTAssertEqual(turned.merges, [5: 2])
    }

    /// It has no length, and would be left with 1 node.
    func testACrossingMappedAsAWayStays() {
        for (follower, merges) in [([2, 5], [:]), ([2, 5, 1], [5: 2])] as [([Int64], [Int64: Int64])] {
            var net = laid([[(-60, 0), (0, 0), (60, 0)], [(0, -60), (0, 0), (0, 60)]])
            net.followerRefs = follower
            net.followerStart = [0, follower.count]
            XCTAssertEqual(plan(net, onePlace: OnePlace(doubled: [DoubledNode(gone: 5, kept: 2)])).merges, merges)
        }
    }

    /// The node is in the line of the second road as well then.
    func testARoadGoesThroughANodeOnItsLine() throws {
        let net = laid([[(-60, 0), (0, 0), (60, 0)], [(0, -60), (0.03, 60)]])
        let found = OnePlaceSearch(network: net, loose: LooseEnds(of: net), limit: 5).find()
        let first = plan(net, onePlace: found)
        XCTAssertEqual(first.inserts.mapValues { $0.map(\.node) }, [1: [2]])
        XCTAssertEqual(first.attached, 1)
        XCTAssertTrue(first.moves.isEmpty)
        // The next region has the crossing too.
        let next = plan(net, earlier: first.changes, onePlace: found)
        XCTAssertEqual(next.inserts[1]?.count, 1)
        XCTAssertEqual(next.attached, 0)
    }

    /// Each end is nearest to 1 of the others.
    func testAllThatMeetsInThePlaceOf2EndsIsJoined() {
        let through: [(Double, Double)] = [(0, -60), (0, 60)]
        for line in [through, [(0, -60), (0, 0), (0, 60)]] {
            let net = laid([[(-60, 0), (0, 0)], [(0, 0), (60, 9)], line])
            let result = plan(net)
            XCTAssertEqual(result.merges, [3: 2])
            XCTAssertEqual(result.inserts.mapValues { $0.map(\.node) }, [2: [2]])
        }
        // The second end is on the through road, and 3 cm from the first one.
        let net = laid([[(-60, 0), (0, 0)], [(0.03, 0), (60, 9)], through])
        XCTAssertEqual(plan(net).inserts.mapValues { $0.map(\.node) }, [0: [3], 2: [2]])
        // Both are short of the through road.
        for (gap, inserts) in [(0.9, [2: [2]]), (1.1, [:])] as [(Double, [Int32: [Int64]])] {
            let short = plan(laid([[(-60, 0), (0, 0)], [(0, 0), (60, 0)], [(-60, -40), (0, -gap), (60, -40)]]))
            XCTAssertEqual(short.merges, [3: 2])
            XCTAssertEqual(short.inserts.mapValues { $0.map(\.node) }, inserts, "\(gap)")
        }
    }

    /// 2 pairs of roads meet with 0.8 m between them, and a road of each pair is nearest to the other.
    func testRoadsThatMeetInPairsAreAllJoined() {
        let net = laid([[(0, 0), (-60, 9)], [(0, 0.1), (-60, 60)], [(0.8, 0), (60, 9)], [(0.8, 0.1), (60, 60)]])
        let result = plan(net)
        var groups = (0..<net.roadCount).map { way in
            Set(net.refs[net.points(of: way)].map(result.standing)).union(
                (result.inserts[Int32(way)] ?? []).map { result.standing($0.node) }
            )
        }
        for _ in groups {
            for at in groups.indices.dropFirst() where !groups[0].isDisjoint(with: groups[at]) {
                groups[0].formUnion(groups[at])
            }
        }
        XCTAssertTrue(groups.allSatisfy { !$0.isDisjoint(with: groups[0]) }, "\(result.decisions)")
    }

    /// It was moved off the line by a region before.
    func testANodeThatWasMovedOffALineIsNotPutIntoIt() {
        let net = laid([[(-60, 0), (0, 0), (60, 0)], [(0, -60), (0, 60)]])
        let found = OnePlaceSearch(network: net, loose: LooseEnds(of: net), limit: 5).find()
        var change = RepairChange(end: 2)
        let there = place((3, 0))
        change.move = (node: 2, lat: there.lat, lon: there.lon)
        XCTAssertEqual(plan(net, earlier: [change], onePlace: found).attached, 0)
    }

    /// The way round the gap goes through it.
    func testACrossingThatHad2NodesIsAWayRound() {
        let roads = [
            [(-60.0, 0.0), (0, 0), (60, 0)], [(0, -30), (0, 0), (0, 30), (20, 30), (20, 3)]
        ]
        let net = laid(roads), found = OnePlaceSearch(network: net, loose: LooseEnds(of: net), limit: 5).find()
        XCTAssertEqual(plan(net).counts, [.joined: 1])
        XCTAssertEqual(plan(net, onePlace: found).counts, [.alreadyJoined: 1])
    }

    func testANodeOnALineIsAWayRound() {
        let net = laid([[(-60, 0), (60, 0)], [(0, -30), (0, 0), (0, 30), (20, 30), (20, 3)]])
        let found = OnePlaceSearch(network: net, loose: LooseEnds(of: net), limit: 5).find()
        XCTAssertEqual(plan(net).counts, [.joined: 1])
        XCTAssertEqual(plan(net, onePlace: found).counts, [.alreadyJoined: 1])
    }

    func testAPierIsJoinedToTheRoadItEndsBy() throws {
        for (gap, counts) in [(0.8, [.joined: 1]), (1.2, [:])] as [(Double, [RepairVerdict: Int])] {
            let result = plan(laid([[(-60, 0), (60, 0)]], routes: [[(5, gap), (5, 40)]]))
            XCTAssertEqual(result.counts, counts, "\(gap)")
        }
    }

    // MARK: Lines that merely run alongside

    func testAPavementRunningBesideARoadIsNotAJunction() {
        let result = plan(
            network([
                Line(id: 10, points: [(45, 33), (45, 33.004)]),
                Line(id: 11, points: [(45 + 2 * metre, 33.001), (45 + 2 * metre, 33.003)])
            ])
        )
        XCTAssertEqual(result.counts[.alongside], 2)
        XCTAssertNil(result.counts[.joined])
    }

    /// The road has a node beside the end of the pavement.
    func testAPavementThatEndsAtANodeOfTheRoadIsNoJunction() {
        let road = [(-100.0, 0.0), (0.0, 0.0), (100.0, 0.0)]
        XCTAssertEqual(plan(laid([road, [(-60, 3), (0, 3)]])).counts, [.alongside: 2])
    }

    /// The road bends 20 m before the end of the pavement.
    func testAPavementBesideABendIsNoJunction() {
        let road = [(-100.0, -60.0), (-20.0, 0.0), (100.0, 0.0)]
        XCTAssertEqual(plan(laid([road, [(-93.8, -51.6), (-21, 3), (0, 3)]])).counts, [.alongside: 2])
    }

    /// Each reaches 2 m past the end of the other.
    func testARoadThatGoesOnAsAnotherIsJoined() {
        XCTAssertEqual(plan(laid([[(-100, 0), (2, 0)], [(-2, 1.5), (100, 1.5)]])).counts, [.joined: 2])
    }

    /// Merged with the end of the other road it runs along the first. As mapped it turned to it.
    func testAWayIsAlongsideFromWhereItsEndIsNow() {
        let roads = [
            [(-100.0, 0.0), (100.0, 0.0)], [(1.35, 5.9), (10, 60)],
            [(-70.0, 40.0), (-40.0, 3.8), (-2.0, 3.8), (0.0, 3.0)]
        ]
        let result = plan(laid(roads))
        XCTAssertEqual(result.merges.count, 1)
        XCTAssertEqual(result.counts, [.joined: 1, .alongside: 1])
    }

    func testAnEndMeetingALineSquarelyIsAJunction() {
        // As near as a parallel pair, but at a right angle.
        let result = plan(shortOfARoad)
        XCTAssertNil(result.counts[.alongside])
        XCTAssertEqual(result.counts[.joined], 1)
    }

    func testASwitchbackArrivingShallowIsStillAJunction() {
        // The last segment comes at the small angle of a pavement, but the way left the roadside
        // farther back.
        let result = plan(
            network([
                Line(id: 10, points: [(45, 33), (45, 33.004)]),
                Line(
                    id: 11,
                    points: [
                        (45 + 30 * metre, 33.0000),
                        (45 + 9 * metre, 33.0016),
                        (45 + 2 * metre, 33.0020)
                    ]
                )
            ])
        )
        XCTAssertNil(result.counts[.alongside])
        XCTAssertEqual(result.counts[.joined], 1)
    }

    // MARK: Invented ids

    func testTwoPassesWithTheirOwnBasesInventDisjointNodes() {
        // The nodes of all extracts go into 1 splitter stream, so each pass numbers from its own
        // base.
        let roads = network(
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
        let (found, loose) = LooseEndSearch(network: roads, limit: 5).candidates()
        let first = RepairPlanner(
            network: roads,
            terrain: nil,
            bridging: true,
            limit: 5,
            inventedIDBase: 1 << 40,
            onePlace: OnePlace()
        )
        .plan(found, loose: loose)
        let second = RepairPlanner(
            network: roads,
            terrain: nil,
            bridging: true,
            limit: 5,
            inventedIDBase: (1 << 40) + (1 << 32),
            onePlace: OnePlace()
        )
        .plan(found, loose: loose)
        let a = Set(first.bridges.map(\.node))
        let b = Set(second.bridges.map(\.node))
        XCTAssertFalse(a.isEmpty)
        XCTAssertTrue(
            a.isDisjoint(with: b),
            "two regions' invented nodes must never share an id"
        )
    }

    // MARK: A route that is there already

    func testAGapWithAWayRoundIsLeftAlone() {
        // The lines meet at their far ends, so a link would be a shortcut that is not on the
        // ground.
        var net = network([
            Line(id: 10, points: [(45, 33), (45, 33.0005), (45, 33.001)]),
            Line(
                id: 11,
                points: [
                    (45 + 3 * metre, 33.001), (45 + 3 * metre, 33.0005),
                    (45, 33)
                ]
            )
        ])
        net.refs[5] = net.refs[0]  // way 11 ends on way 10's first node
        let result = plan(net)
        XCTAssertGreaterThanOrEqual(result.counts[.alreadyJoined] ?? 0, 1)
        XCTAssertNil(result.counts[.joined])
    }

    func testAGapTooNarrowToMatterIsClosedEvenWithAWayRound() {
        // Under 1 m the ends are within 1 unit of the finest zoom.
        var net = network([
            Line(id: 10, points: [(45, 33), (45, 33.0005), (45, 33.001)]),
            Line(
                id: 11,
                points: [
                    (45 + 0.5 * metre, 33.001), (45 + 0.5 * metre, 33.0005),
                    (45, 33)
                ]
            )
        ])
        net.refs[5] = net.refs[0]
        let result = plan(net)
        XCTAssertEqual(result.counts[.joined] ?? 0, 1)
    }

    // MARK: Repairs seen by the repairs that follow

    func testThreeTracksMeetingOneRoadEachGetTheirOwnJunction() {
        // Each track gets a junction of its own.
        var lines = [Line(id: 10, points: [(45, 33), (45, 33.01)])]
        for i in 0..<3 {
            let lon = 33.001 + Double(i) * 0.0004
            lines.append(
                Line(
                    id: Int64(11 + i),
                    points: [(45 + 2 * metre, lon), (45 + 0.002, lon)]
                )
            )
        }
        let result = plan(network(lines))
        XCTAssertEqual(result.counts[.joined], 3)
        XCTAssertEqual(result.inserts[0]?.count, 3)  // all 3 land on way 10
    }

    func testEveryVerdictIsCountedExactlyOnce() {
        let result = plan(shortOfARoad)
        XCTAssertEqual(result.counts.values.reduce(0, +), 1)
    }

    func testNothingToRepairLeavesAnEmptyPlan() {
        let result = plan(
            network([
                Line(id: 10, points: [(45, 33), (45, 33.002)]),
                Line(id: 11, points: [(46, 34), (46, 34.002)])
            ])
        )
        XCTAssertTrue(result.moves.isEmpty)
        XCTAssertTrue(result.inserts.isEmpty)
        XCTAssertTrue(result.merges.isEmpty)
        XCTAssertTrue(result.bridges.isEmpty)
    }

    /// The end of the first road is merged into the second, and then both reach for the first.
    func testANodeIsNotPutIntoALineItIsTheEndOf() {
        let result = plan(
            network([
                Line(id: 1, points: [(42.5009433, 1.5011612), (42.4998708, 1.5014708)]),
                Line(id: 2, points: [(42.4998709, 1.501471), (42.4996476, 1.5016768)]),
                Line(id: 3, points: [(42.5006997, 1.5005385), (42.4998709, 1.5014707)])
            ])
        )
        XCTAssertEqual(result.merges, [2: 3, 6: 3])
        XCTAssertTrue(result.inserts.isEmpty)
        XCTAssertEqual(result.counts, [.joined: 2, .sameNode: 4])
    }

    /// 3 ends within centimetres: the first is merged into the second, and that one into the third.
    func testAMergeChainIsFlattenedSoOneSubstitutionIsEnough() {
        let result = roads(
            [
                (1, [(-0.01, 0), (69, 58)]), (2, [(-0.03, 0), (-69, -58)]), (3, [(0, -0.01), (-58, -69)])
            ],
            limit: 5
        )
        XCTAssertEqual(result.merges.count, 2)
        for (_, stands) in result.merges {
            XCTAssertNil(result.merges[stands], "a merge points at a node that is gone")
        }
    }

    // MARK: The way round

    /// The side road leaves the long one and comes back 3 m short of it, 657 m on by the road.
    func testTheWayRoundDoesNotDependOnThePointsOfTheOtherRoad() {
        let side: [(Double, Double)] = [(0, 0), (0, 30), (300, 30), (300, 3)]
        for main in [[(0.0, 0.0), (2000.0, 0.0)], [(0, 0), (290, 0), (310, 0), (2000, 0)]] {
            var net = network(metres: [(1, main), (2, side)])
            net.refs[main.count] = net.refs[0]
            XCTAssertEqual(plan(net).counts, [.joined: 1], "\(main.count) points")
        }
    }

    /// 390 m by the road, with a segment 370 m long.
    func testTheWayRoundDoesNotDependOnTheDirectionOfAWay() {
        let side: [(Double, Double)] = [(0, 0), (180, 20), (181, 3)]
        for phase in 0..<20 {
            for isReversed in [false, true] {
                let points = isReversed ? side.reversed() : side
                var net = network(
                    metres: [(1, [(0, 0), (2000, 0)]), (2, points)],
                    lat: 60,
                    lon: 33 + Double(phase) * 3e-4
                )
                net.refs[isReversed ? 4 : 2] = net.refs[0]
                XCTAssertEqual(plan(net).counts, [.alreadyJoined: 1], "\(phase) \(isReversed)")
            }
        }
    }

    // MARK: Barriers

    /// Merged away, the barrier would stand beside the road.
    func testABarrierStaysOnItsRoad() throws {
        for (barrier, isKept) in [(Int64(2), true), (3, true), (0, false)] {
            for isReversed in [false, true] {
                var net = network(metres: [(1, [(0, 0), (100, 0)]), (2, [(102, 0), (200, 0)])])
                if isReversed { net = network(metres: [(1, [(102, 0), (200, 0)]), (2, [(0, 0), (100, 0)])]) }
                net.barriers = isReversed && barrier != 0 ? [barrier == 2 ? 4 : 1] : [barrier]
                let result = plan(net)
                let (gone, kept) = try XCTUnwrap(result.merges.first)
                XCTAssertEqual(result.merges.count, 1)
                if isKept { XCTAssertEqual([kept], net.barriers) }
                XCTAssertEqual(Array(result.moves.keys), [kept])
                XCTAssertNotEqual(gone, kept)
            }
        }
    }

    /// With 1 of them gone the way would be open past the other.
    func testOf2BarriersNeitherGoes() {
        for gap in [0, 0.5, 2] {
            var net = network(metres: [(1, [(0, 0), (100, 0)]), (2, [(100 + gap, 0), (200, 0)])])
            net.barriers = [2, 3]
            let result = plan(net)
            XCTAssertEqual(result.merges, [:], "\(gap)")
            XCTAssertEqual(result.counts[.extended("barrier")], 1, "\(gap)")
            XCTAssertEqual(result.inserts.values.flatMap { $0 }.map(\.node), [3], "\(gap)")
        }
    }

    // MARK: Past the outline

    /// The road an end past the outline goes on as may be in another extract only.
    func testAnEndPastTheOutlineIsLeftAsMapped() {
        let net = shortOfARoad
        func found(_ box: [OutlineRing.Point]) -> Int {
            LooseEndSearch(network: net, limit: 5, outline: RegionOutline(rings: [OutlineRing(points: box)]))
                .candidates().found.count
        }
        XCTAssertEqual(found([(32, 44), (34, 44), (34, 46), (32, 46)]), 1)
        XCTAssertEqual(found([(32, 44), (33.0005, 44), (33.0005, 46), (32, 46)]), 0)
    }

    // MARK: Across 180 deg

    func testARoadAcrossTheMeridianIsNotALineRoundTheEarth() throws {
        var net = network([
            Line(id: 1, points: [(-16.5, 179.9999), (-16.5, 180.0003)]),
            Line(id: 2, points: [(-16.5 + 2 * metre, 180.0001), (-16.49, 180.0001)]),
            Line(id: 3, points: [(-16.5 + 2 * metre, 10), (-16.49, 10)])
        ])
        net.level = [0, 0, 0]
        let result = plan(net)
        XCTAssertEqual(result.counts, [.joined: 1])
        XCTAssertEqual(try XCTUnwrap(result.moves.values.first).lon, -179.9999, accuracy: 1e-9)
    }

    private func network(
        metres lines: [(Int64, [(Double, Double)])],
        lat: Double = 45,
        lon: Double = 33
    ) -> RoadNetwork {
        let east = metre / cos(lat * .pi / 180)
        return network(
            lines.map { id, points in Line(id: id, points: points.map { (lat + $0.1 * metre, lon + $0.0 * east) }) }
        )
    }

    func testAStoppedPlanEndsWhereItIs() {
        let network = shortOfARoad, (found, loose) = LooseEndSearch(network: network, limit: 5).candidates()
        var planner = RepairPlanner(network: network, terrain: nil, bridging: false, limit: 5, onePlace: OnePlace())
        planner.shouldStop = { true }
        XCTAssertTrue(planner.plan(found, loose: loose).decisions.isEmpty)
    }

    /// The last 2 points are in 1 place.
    /// The end has no direction of its own, and a stub is too short to look back along.
    func testAStubWithADoubledEndIsNoPavement() {
        let road = [(-100.0, 0.0), (100.0, 0.0)]
        let stubs = [[(0.0, 11.0), (0.0, 3.0)], [(0.0, 11.0), (0.0, 3.0), (0.0, 3.0)]]
        let counts = stubs.map { plan(laid([road, $0])).counts }
        XCTAssertNil(counts[0][.alongside])
        XCTAssertEqual(counts[0], counts[1])
    }

    func testAPavementWithADoubledEndIsAlongsideToo() {
        let road = [(-100.0, 0.0), (100.0, 0.0)]
        for pavement in [[(-60.0, 3.0), (0.0, 3.0)], [(-60.0, 3.0), (0.0, 3.0), (0.0, 3.0)]] {
            XCTAssertEqual(plan(laid([road, pavement])).counts, [.alongside: 2])
        }
    }
}
