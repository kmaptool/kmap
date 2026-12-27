import XCTest

@testable import kmap

final class LooseEndSearchTests: XCTestCase {
    private let metre = 1 / GroundMetres.perDegree

    /// A network of straight ways, each given as its points in degrees.
    private func network(
        _ ways: [(
            id: Int64, level: Int32,
            points: [(lat: Double, lon: Double)]
        )]
    ) -> RoadNetwork {
        var network = RoadNetwork()
        var nextRef: Int64 = 1
        for way in ways {
            for point in way.points {
                network.refs.append(nextRef)
                network.lat.append(point.lat)
                network.lon.append(point.lon)
                nextRef += 1
            }
            network.wayID.append(way.id)
            network.level.append(way.level)
            network.start.append(Int32(network.refs.count))
        }
        return network
    }

    func testAnEndStoppingShortOfALineIsFound() {
        // A track that ends 2 m from a road.
        let net = network([
            (10, 0, [(45, 33), (45, 33.001)]),
            (11, 0, [(45 + 2 * metre, 33.0005), (45 + 0.001, 33.0005)])
        ])
        let (found, _) = LooseEndSearch(network: net, limit: 5).candidates()
        XCTAssertEqual(found.count, 1)
        XCTAssertEqual(found[0].end.way, 1)
        XCTAssertFalse(found[0].end.atEnd)
        XCTAssertEqual(found[0].line.way, 0)
        XCTAssertEqual(found[0].line.distance, 2, accuracy: 0.2)
    }

    /// At 70 N an end 40 m east of a road is more than 1 cell away.
    func testAnEastWestGapFarNorthIsFound() {
        let metreEast = 1 / (GroundMetres.perDegree * cos(70 * .pi / 180))
        let net = network([
            (10, 0, [(70, 20), (70.001, 20)]),
            (11, 0, [(70.0005, 20 + 40 * metreEast), (70.0005, 20.01)])
        ])
        let (found, _) = LooseEndSearch(network: net, limit: 50).candidates()
        XCTAssertEqual(found.count, 1)
        XCTAssertEqual(found.first?.line.distance ?? 0, 40, accuracy: 1)
    }

    func testAGapWiderThanTheLimitIsNotACandidate() {
        let net = network([
            (10, 0, [(45, 33), (45, 33.001)]),
            (11, 0, [(45 + 20 * metre, 33.0005), (45 + 0.001, 33.0005)])
        ])
        let (found, _) = LooseEndSearch(network: net, limit: 5).candidates()
        XCTAssertTrue(found.isEmpty)
    }

    /// A hairpin that comes back near itself is 1 road, and a loop ends on itself.
    func testARoadIsJoinedToItselfOnlyInItsPlace() {
        for (metres, count) in [(1.1, 0), (0.9, 1)] {
            for isReversed in [false, true] {
                let points = [(45, 33), (45, 33.001), (45.0005, 33.001), (45 + metres * metre, 33.0005)]
                let net = network([(10, 0, isReversed ? points.reversed() : points)])
                let found = LooseEndSearch(network: net, limit: 5).candidates().found
                XCTAssertEqual(found.count, count, "\(metres) \(isReversed)")
                XCTAssertEqual(found.first?.line.way, count == 0 ? nil : 0)
            }
        }
    }

    func testALastSegmentOnTheOneBeforeIsNoLoop() {
        for isReversed in [false, true] {
            let points = [(45, 33), (45, 33.001), (45 + 0.5 * metre, 33.0005)]
            let net = network([(10, 0, isReversed ? points.reversed() : points)])
            XCTAssertTrue(LooseEndSearch(network: net, limit: 5).candidates().found.isEmpty)
        }
    }

    /// Its own points are near it, and it does not come back to them.
    func testAShortLastSegmentIsNoLoop() {
        let points = (0..<12).map { (45 + Double($0) * 0.3 * metre, 33.0) }
        XCTAssertTrue(LooseEndSearch(network: network([(10, 0, points)]), limit: 5).candidates().found.isEmpty)
    }

    /// The number of ends found for a road that ends so many metres north of another line.
    private func found(_ metres: Double, of level: Int32, by line: Int32, at lon: Double = 33.0005) -> Int {
        let net = network([
            (10, line, [(45, 33), (45, 33.001)]), (11, level, [(45 + metres * metre, lon), (45.001, lon)])
        ])
        return LooseEndSearch(network: net, limit: 5).candidates().found.count { $0.end.way == 1 }
    }

    private let bridge = RoadLevel.of(layer: "1", bridge: "yes", tunnel: "no")
    private let tunnel = RoadLevel.of(layer: "-1", bridge: "no", tunnel: "yes")

    func testAnEndUnderABridgeIsNotOnIt() {
        XCTAssertEqual(found(0.5, of: 0, by: bridge), 0)
        XCTAssertEqual(found(0.5, of: 0, by: 0), 1)
    }

    func testABridgeEndsOnTheRoadInItsPlace() {
        XCTAssertEqual(found(0.9, of: bridge, by: 0), 1)
        XCTAssertEqual(found(1.1, of: bridge, by: 0), 0)
        XCTAssertEqual(found(0.5, of: tunnel, by: 0), 0, "a garage under the street")
        XCTAssertEqual(found(0.5, of: bridge, by: tunnel), 0)
    }

    func testAnEndInThePlaceOfALineMeetsItOnAnyLevel() {
        for (one, other) in [(0, bridge), (0, tunnel), (tunnel, 0), (bridge, tunnel)] {
            XCTAssertEqual(found(0.04, of: one, by: other), 1, "\(one) \(other)")
            XCTAssertEqual(found(0.06, of: one, by: other), 0, "\(one) \(other)")
        }
    }

    func testALayerAloneIsNoBridge() {
        for layer in [Int32(-4), 4] {
            XCTAssertEqual(found(0.9, of: 0, by: layer), 1)
            XCTAssertEqual(found(0.9, of: layer, by: 0), 1)
            XCTAssertEqual(found(1.1, of: 0, by: layer), 0)
        }
    }

    /// A platform of a layer has the node where the bridge ends.
    func testABridgeThatGoesOnAsAPlatformIsNotOnTheRoadUnderIt() {
        for (level, count) in [(bridge, 0), (0, 1)] {
            var net = network([
                (10, 0, [(45, 33), (45, 33.001)]), (11, level, [(45 + 0.04 * metre, 33.0005), (45.001, 33.0005)]),
                (12, 4, [(45 + 0.04 * metre, 33.0005), (44.999, 33.0005)])
            ])
            net.refs[4] = 3
            net.routeCount = 1
            let found = LooseEndSearch(network: net, limit: 5).candidates().found
            XCTAssertEqual(found.count { $0.end.way == 1 }, count, "\(level)")
        }
    }

    /// The platform has its own ends too, 40 m off.
    func testARoadMeetsThePlatformInItsPlace() {
        for (metres, limit, count) in [(0.9, 5.0, 1), (1.1, 5, 0), (0.9, 0.5, 0)] {
            var net = network([
                (11, 0, [(45 + metres * metre, 33.0005), (45.001, 33.0005)]), (12, 0, [(45, 33), (45, 33.001)])
            ])
            net.routeCount = 1
            let (found, loose) = LooseEndSearch(network: net, limit: limit).candidates()
            XCTAssertEqual(found.map(\.line.way), count == 0 ? [] : [1])
            XCTAssertEqual(loose.all().map(\.way), [0, 0, 1, 1])
        }
    }

    func testAPierIsNotJoinedToAPier() {
        for (piers, count) in [(1, 1), (2, 0)] {
            var net = network([
                (11, 0, [(45, 33), (45, 33.001)]), (12, 0, [(45 + 0.9 * metre, 33.0005), (45.001, 33.0005)])
            ])
            net.routeCount = piers
            XCTAssertEqual(LooseEndSearch(network: net, limit: 5).candidates().found.count, count)
        }
    }

    /// Both are at the end of the bridge or of the tunnel.
    func test2EndsIn1PlaceMeetOnAnyLevel() {
        for (one, other) in [(0, bridge), (bridge, 0), (0, tunnel), (tunnel, 0), (bridge, tunnel)] {
            XCTAssertEqual(found(0.5, of: one, by: other, at: 33.001), 1, "\(one) \(other)")
            XCTAssertEqual(found(1.1, of: one, by: other, at: 33.001), 0, "\(one) \(other)")
        }
    }

    /// Nothing goes on from its end.
    func testAPierOfALayerEndsOnTheRoad() {
        for (layer, count) in [(Int32(0), 1), (4, 1), (bridge, 1), (tunnel, 0)] {
            var net = network([
                (10, 0, [(45, 33), (45, 33.001)]), (11, layer, [(45 + 0.6 * metre, 33.0005), (45.001, 33.0005)])
            ])
            net.routeCount = 1
            XCTAssertEqual(LooseEndSearch(network: net, limit: 5).candidates().found.count, count, "\(layer)")
        }
    }

    func testAnEndAlreadyOnTheOtherLineIsNotACandidate() {
        // The 2 ends share a node.
        var net = network([
            (10, 0, [(45, 33), (45, 33.001)]),
            (11, 0, [(45, 33.001), (45 + 0.001, 33.001)])
        ])
        net.refs[2] = net.refs[1]  // way 11 starts on way 10's last node
        let (found, _) = LooseEndSearch(network: net, limit: 5).candidates()
        XCTAssertTrue(found.isEmpty)
    }

    func testTheNearestLineIsTheOneKept() {
        let net = network([
            (10, 0, [(45 + 4 * metre, 33), (45 + 4 * metre, 33.001)]),
            (11, 0, [(45 - 1 * metre, 33), (45 - 1 * metre, 33.001)]),
            (12, 0, [(45, 33.0005), (45 + 0.001, 33.0005)])
        ])
        let (found, _) = LooseEndSearch(network: net, limit: 5).candidates()
        // The southern end of way 12: a road is 4 m north, another 1 m south.
        let mine = found.first { $0.end.way == 2 && !$0.end.atEnd }
        XCTAssertEqual(mine?.line.way, 1)  // 1 m away
        XCTAssertEqual(mine?.line.distance ?? 0, 1, accuracy: 0.2)
    }

    func testEveryLineInThePlaceOfAnEndIsFoundOnce() {
        func road(_ id: Int64, _ metres: Double) -> (Int64, Int32, [(lat: Double, lon: Double)]) {
            // The node is by the end: 2 segments are as near.
            (id, 0, [33, 33.0005, 33.001].map { (45 - metres * metre, $0) })
        }
        let net = network([
            road(10, 0.9), road(11, 0.4), road(12, 1.1), (13, 0, [(45, 33.0005), (45.001, 33.0005)])
        ])
        let found = LooseEndSearch(network: net, limit: 5).candidates().found.filter { $0.end.way == 3 }
        XCTAssertEqual(found.map(\.line.way), [1, 0], "the nearest one first")
    }

    func testBothEndsOfAWayCanBeCandidates() {
        let net = network([
            (10, 0, [(45, 33), (45, 33.002)]),
            (11, 0, [(45 + 2 * metre, 33.0005), (45 + 2 * metre, 33.0015)])
        ])
        let (found, _) = LooseEndSearch(network: net, limit: 5).candidates()
        XCTAssertEqual(found.count, 2)
        XCTAssertEqual(Set(found.map(\.end.atEnd)), [false, true])
    }

    func testAnEndFarFromEverythingIsNotACandidate() {
        let net = network([
            (10, 0, [(45, 33), (45, 33.001)]),
            (11, 0, [(46, 34), (46, 34.001)])
        ])
        let (found, _) = LooseEndSearch(network: net, limit: 5).candidates()
        XCTAssertTrue(found.isEmpty)
    }

    func testALongSegmentIsStillNoticedByAnEndBesideItsMiddle() {
        // The segment goes through many cells, and the end is beside its middle.
        let net = network([
            (10, 0, [(45, 33), (45, 33.05)]),
            (11, 0, [(45 + 2 * metre, 33.025), (45 + 0.001, 33.025)])
        ])
        let (found, _) = LooseEndSearch(network: net, limit: 5).candidates()
        XCTAssertEqual(found.count, 1)
        XCTAssertEqual(found[0].line.distance, 2, accuracy: 0.2)
    }

    func testASegmentRunningNorthIsNoticedToo() {
        // The walk over the cells goes along the longer axis.
        let net = network([
            (10, 0, [(45, 33), (45.05, 33)]),
            (11, 0, [(45.025, 33 + 2 * metre), (45.025, 33 + 0.001)])
        ])
        let (found, _) = LooseEndSearch(network: net, limit: 5).candidates()
        XCTAssertEqual(found.count, 1)
    }

    func testAnEndPastTheOutlineIsLeftToAnotherRegion() {
        let net = network([
            (10, 0, [(45, 33), (45, 33.001)]),
            (11, 0, [(45 + 2 * metre, 33.0005), (45 + 0.001, 33.0005)])
        ])
        func box(_ west: Double, _ east: Double) -> RegionOutline {
            RegionOutline(rings: [OutlineRing(points: [(west, 44), (east, 44), (east, 46), (west, 46)])])
        }
        for (outline, count) in [(nil, 1), (box(32, 34), 1), (box(34, 35), 0)] as [(RegionOutline?, Int)] {
            let search = LooseEndSearch(network: net, limit: 5, outline: outline)
            let (found, loose) = search.candidates()
            XCTAssertEqual(found.count, count)
            // The end is in no route still, and may be a partner.
            XCTAssertEqual(loose.all().count, 4 - (1 - count))
        }
    }
}
