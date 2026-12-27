import XCTest

@testable import kmap

/// The routing graph around the gaps, and the shortest path over it. By the length of the way round
/// a gap is repaired or left.
final class LocalGraphTests: XCTestCase {
    private let metre = 1 / GroundMetres.perDegree

    /// The edges are in metres.
    private func graph(_ edges: [(Int64, Int64, Double)]) -> LocalGraph {
        var graph = LocalGraph(network: RoadNetwork(), around: [])
        for (a, b, metres) in edges { graph.link(a, b, metres) }
        return graph
    }

    func testAWayRoundIsMeasuredAlongTheEdges() {
        // 1-2-3, 10 m each.
        var g = graph([(1, 2, 10), (2, 3, 10)])
        XCTAssertEqual(g.detour(from: 1, to: (3, 3), cap: 100) ?? 0, 20, accuracy: 0.001)
    }

    func testTheShorterOfTwoWaysRoundIsTheAnswer() {
        var g = graph([
            (1, 2, 10), (2, 4, 10),  // 20
            (1, 3, 3), (3, 4, 4)
        ])  // 7
        XCTAssertEqual(g.detour(from: 1, to: (4, 4), cap: 100) ?? 0, 7, accuracy: 0.001)
    }

    func testEitherOfTwoTargetsWillDo() {
        // The pair is the 2 ends of the segment a loose end reaches for.
        var g = graph([(1, 2, 5), (2, 3, 100)])
        XCTAssertEqual(g.detour(from: 1, to: (3, 2), cap: 1000) ?? 0, 5, accuracy: 0.001)
    }

    func testAWayRoundPastTheCapIsNoWayRound() {
        var g = graph([(1, 2, 300), (2, 3, 300)])
        XCTAssertNil(g.detour(from: 1, to: (3, 3), cap: 400))
    }

    func testNoConnectionAtAllIsNoWayRound() {
        var g = graph([(1, 2, 10), (3, 4, 10)])
        XCTAssertNil(g.detour(from: 1, to: (4, 4), cap: 1000))
    }

    func testANodeTheGraphNeverHeardOfIsNoWayRound() {
        var g = graph([(1, 2, 10)])
        XCTAssertNil(g.detour(from: 99, to: (2, 2), cap: 1000))
        XCTAssertNil(g.detour(from: 1, to: (98, 99), cap: 1000))
    }

    func testAnEndReachingItsOwnNodeIsNoDistanceAtAll() {
        var g = graph([(1, 2, 10)])
        XCTAssertEqual(g.detour(from: 1, to: (1, 2), cap: 100) ?? -1, 0, accuracy: 0.001)
    }

    func testTheAnswerDoesNotChangeWhenAskedTwice() {
        // The search uses its memory again, so the marks of one call must not reach the next.
        var g = graph([(1, 2, 10), (2, 3, 10), (3, 4, 10), (10, 11, 5)])
        let first = g.detour(from: 1, to: (4, 4), cap: 100)
        let other = g.detour(from: 10, to: (11, 11), cap: 100)
        let again = g.detour(from: 1, to: (4, 4), cap: 100)
        XCTAssertEqual(first ?? 0, 30, accuracy: 0.001)
        XCTAssertEqual(other ?? 0, 5, accuracy: 0.001)
        XCTAssertEqual(again ?? 0, 30, accuracy: 0.001)
    }

    func testALinkAddedLaterIsUsed() {
        // A repair is added to the graph at once, for the gaps after it.
        var g = graph([(1, 2, 10), (3, 4, 10)])
        XCTAssertNil(g.detour(from: 1, to: (4, 4), cap: 1000))
        g.link(2, 3, 1)
        XCTAssertEqual(g.detour(from: 1, to: (4, 4), cap: 1000) ?? 0, 21, accuracy: 0.001)
    }

    func testANodeMergedIntoAnotherTakesItsConnectionsAlong() {
        var g = graph([(1, 2, 10), (3, 4, 10)])
        g.link(3, 2, 0)  // node 3 is gone; node 2 stands for it
        XCTAssertEqual(g.detour(from: 1, to: (4, 4), cap: 1000) ?? 0, 20, accuracy: 0.001)
    }

    func testMergingANodeTheGraphNeverHeardOfChangesNothing() {
        var g = graph([(1, 2, 10)])
        g.link(99, 2, 0)
        XCTAssertEqual(g.detour(from: 1, to: (2, 2), cap: 100) ?? 0, 10, accuracy: 0.001)
    }

    func testAGraphOfManyNodesStillFindsTheShortWay() {
        // A chain of 1000 nodes with a short cut across it.
        var edges: [(Int64, Int64, Double)] = []
        for i in Int64(1)..<1_000 { edges.append((i, i + 1, 10)) }
        edges.append((1, 999, 15))
        var g = graph(edges)
        XCTAssertEqual(
            g.detour(from: 1, to: (1000, 1000), cap: 10_000) ?? 0,
            25,
            accuracy: 0.001
        )
    }

    // MARK: Building it from a network

    func testOnlyTheGroundAroundACandidateIsBuilt() {
        // A distant way cannot be part of an answer.
        var network = RoadNetwork()
        func addWay(_ id: Int64, _ points: [(Double, Double)], refs: [Int64]) {
            for (index, point) in points.enumerated() {
                network.refs.append(refs[index])
                network.lat.append(point.0)
                network.lon.append(point.1)
            }
            network.wayID.append(id)
            network.level.append(0)
            network.start.append(Int32(network.refs.count))
        }
        addWay(10, [(45, 33), (45, 33.001)], refs: [1, 2])
        addWay(11, [(45, 33.001), (45, 33.002)], refs: [2, 3])
        addWay(12, [(50, 40), (50, 40.001)], refs: [4, 5])  // far away

        let end = RoadEnd(way: 0, atEnd: false)
        var g = LocalGraph(network: network, around: [end])
        XCTAssertNotNil(g.detour(from: 1, to: (3, 3), cap: 1000))
        XCTAssertNil(g.detour(from: 4, to: (5, 5), cap: 1000))
    }

    /// At 80 N a coarse cell is 97 m from west to east, and the chain is in 4 of them.
    func testTheGroundFarNorthIsAsWideAsADetour() {
        var network = RoadNetwork()
        network.refs = [1, 2, 3, 4, 5]
        network.lat = [80, 80, 80, 80, 80]
        network.lon = [33.001, 33.005, 33.009, 33.013, 33.017]
        network.wayID = [10]
        network.level = [0]
        network.start = [0, 5]
        var graph = LocalGraph(network: network, around: [RoadEnd(way: 0, atEnd: false)])
        XCTAssertEqual(graph.detour(from: 1, to: (5, 5), cap: 1000) ?? 0, 309, accuracy: 1)
    }

    func testEdgeLengthsComeOutInMetres() {
        var network = RoadNetwork()
        network.refs = [1, 2]
        network.lat = [45, 45 + 100 / GroundMetres.perDegree]
        network.lon = [33, 33]
        network.wayID = [10]
        network.level = [0]
        network.start = [0, 2]
        var g = LocalGraph(
            network: network,
            around: [RoadEnd(way: 0, atEnd: false)]
        )
        XCTAssertEqual(g.detour(from: 1, to: (2, 2), cap: 1000) ?? 0, 100, accuracy: 0.5)
    }

    func testAMergeCarriesTheEdgesTheGraphWasBuiltWith() {
        // 2 ways of the network, 1-2-3 and 4-5, 100 m a step. Node 4 merged into 3 brings its edge
        // along.
        let step = 100 / GroundMetres.perDegree
        var network = RoadNetwork()
        network.refs = [1, 2, 3, 4, 5]
        network.lat = [45, 45 + step, 45 + 2 * step, 45 + 2 * step, 45 + 3 * step]
        network.lon = [33, 33, 33, 33.0001, 33.0001]
        network.wayID = [10, 11]
        network.level = [0, 0]
        network.start = [0, 3, 5]
        var g = LocalGraph(network: network, around: [RoadEnd(way: 0, atEnd: false)])
        XCTAssertNil(g.detour(from: 1, to: (5, 5), cap: 10_000), "not joined yet")
        g.link(4, 3, 0)
        XCTAssertEqual(g.detour(from: 1, to: (5, 5), cap: 10_000) ?? 0, 300, accuracy: 1)
        // A node linked after the build has only linked edges.
        g.link(5, 9, 50)
        XCTAssertEqual(g.detour(from: 1, to: (9, 9), cap: 10_000) ?? 0, 350, accuracy: 1)
        // Merged into 1, node 9 brings its linked edge too: 2-1-5 is 100 + 50 m.
        g.link(9, 1, 0)
        XCTAssertEqual(g.detour(from: 2, to: (5, 5), cap: 10_000) ?? 0, 150, accuracy: 1)
    }

    func testARouteToANodeThatIsGoneLeadsOverTheOneInItsPlace() {
        var g = LocalGraph(network: RoadNetwork(), around: [])
        g.link(1, 2, 10)
        g.link(3, 4, 10)
        g.link(3, 2, 0)
        XCTAssertEqual(g.detour(from: 1, to: (3, 3), cap: 100), 10)
        XCTAssertEqual(g.detour(from: 1, to: (4, 4), cap: 100), 20)
    }

    /// The nearer node by the road may be the farther one from the place.
    func testAWayRoundIsMeasuredToThePlaceBetweenTheNodes() {
        var g = graph([(1, 2, 10), (1, 3, 30)])
        XCTAssertEqual(g.detour(from: 1, to: (2, 3), rests: (100, 5), cap: 400), 35)
        XCTAssertEqual(g.detour(from: 1, to: (3, 2), rests: (5, 100), cap: 400), 35)
        XCTAssertEqual(g.detour(from: 1, to: (2, 3), rests: (20, 5), cap: 400), 30)
        XCTAssertNil(g.detour(from: 1, to: (2, 3), rests: (100, 5), cap: 34))
    }

    /// The search meets node 3 over the long edge at first.
    func testAShorterWayFoundLaterIsTaken() {
        var g = graph([(1, 3, 30), (1, 2, 5), (2, 3, 5), (3, 4, 1)])
        XCTAssertEqual(g.detour(from: 1, to: (4, 4), cap: 100), 11)
    }
}
