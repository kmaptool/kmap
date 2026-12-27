import XCTest

@testable import kmap

final class DoubledNodeSearchTests: RepairPlannerTestCase {
    /// 2 roads that cross in the middle, each with a node there. These are nodes 2 and 5.
    private func crossing(levels: [Int32] = [0, 0], apart: Double = 0) -> RoadNetwork {
        var network = laid([[(-60, 0), (0, 0), (60, 0)], [(0, -60), (0, apart), (0, 60)]])
        network.level = levels
        return network
    }

    private func nodes(_ network: RoadNetwork) -> [DoubledNode] {
        OnePlaceSearch(network: network, loose: LooseEnds(of: network), limit: 5).find().doubled
    }

    func testACrossingMappedWithANodeForEachRoadIs1Node() {
        XCTAssertEqual(nodes(crossing()), [DoubledNode(gone: 5, kept: 2)])
        XCTAssertEqual(nodes(crossing(apart: 0.1)), [])
    }

    func testABridgeIsNoCrossing() {
        XCTAssertEqual(nodes(crossing(levels: [0, 6])), [])
        XCTAssertEqual(nodes(crossing(levels: [6, 6])).count, 1)
    }

    /// It is on 1 of the roads.
    func testABarrierStaysOnItsRoad() {
        for node in [Int64(2), 5] {
            var network = crossing()
            network.barriers = [node]
            XCTAssertEqual(nodes(network), [])
        }
    }

    func testADeadEndStays() {
        var network = crossing()
        network.noExit = [5]
        XCTAssertEqual(nodes(network), [])
    }

    /// The second road has 2 nodes there, of which 1 is that of the first road.
    func testARoadIsNotJoinedToItself() {
        let roads = [[(-60.0, 0.0), (0, 0), (60, 0)], [(0, -60), (0, 0), (40, 40), (0, 0), (0, 60)]]
        XCTAssertEqual(nodes(laid(roads)), [DoubledNode(gone: 5, kept: 2)])
    }

    /// It has 4 nodes there in a row, none of which is to be another.
    func testARoadThatStaysInThePlaceIsNotFolded() {
        let roads = [
            [(-60.0, 0.0), (0, 0), (0, 0), (0, 0), (0, 0), (60, 0)], [(0, -60), (0, 0), (0, 60)]
        ]
        XCTAssertEqual(nodes(laid(roads)), [DoubledNode(gone: 8, kept: 2)])
    }

    /// A node of the ground, one where a bridge begins, and one of the bridge.
    func testANodeIsOfTheLevelsOfAllItsRoads() {
        let roads = [
            [(-60.0, 0.0), (0, 0), (60, 0)], [(0, -60), (0, 0)], [(0, 0), (0, 60)], [(-60, -60), (0, 0), (60, 60)]
        ]
        var network = laid(roads)
        network.level = [0, 0, 6, 6]
        network.refs[5] = network.refs[4]
        XCTAssertEqual(nodes(network), [DoubledNode(gone: 5, kept: 2), DoubledNode(gone: 9, kept: 2)])
    }

    /// Node 1 is of the ground, 2 of a bridge, and 3 of both. Any of them may be the last mapped.
    func testTheOrderOfTheNodesDoesNotMatter() {
        for order in [[0, 1, 2], [2, 1, 0], [0, 2, 1]] {
            let kinds: [[Int32]] = [[0], [6], [0, 6]]
            var roads: [[(Double, Double)]] = [], levels: [Int32] = [], shared: [Int] = []
            for kind in order.map({ kinds[$0] }) {
                if kind.count > 1 { shared.append(roads.count * 3 + 1) }
                for level in kind {
                    let turn = Double(roads.count) * 10
                    roads.append([(-60, turn), (0, 0), (60, turn)])
                    levels.append(level)
                }
            }
            var network = laid(roads)
            network.level = levels
            network.refs[shared[0] + 3] = network.refs[shared[0]]
            let found = nodes(network)
            XCTAssertEqual(found.count, 2, "\(order)")
            XCTAssertEqual(Set(found.map(\.kept)), [2])
        }
    }

    /// A road from each of its 2 nodes there.
    func testARingWith2NodesWhereItClosesIsClosed() {
        var network = laid([
            [(0, 0), (30, 0), (30, 30), (0, 0)], [(0, 0), (-60, 0)], [(0, 0), (0, -60)]
        ])
        network.refs[4] = 1
        network.refs[6] = 4
        XCTAssertEqual(nodes(network), [DoubledNode(gone: 4, kept: 1)])
    }

    func testARoadThroughTheNodeOfAPierIsJoinedToIt() {
        let network = laid([[(-60, 0), (0, 0), (60, 0)]], routes: [[(0, -60), (0, 0), (0, 60)]])
        XCTAssertEqual(nodes(network), [DoubledNode(gone: 5, kept: 2)])
    }

    /// The roads meet in a node that both have, or 1 road has both.
    func testRoadsThatMeetAreLeft() {
        var shared = crossing()
        shared.refs[4] = 2
        XCTAssertEqual(nodes(shared), [])
        XCTAssertEqual(nodes(laid([[(-60, 0), (0, 0), (0, 40), (0, 0), (60, 0)]])), [])
    }

    func testALooseEndIsRepairedAsOne() {
        XCTAssertEqual(nodes(laid([[(-60, 0), (0, 0), (60, 0)], [(0, 0), (0, 60)]])), [])
    }

    /// The first is of the ground, the next 2 of a bridge, and the last of the ground.
    func testMoreNodesIn1PlaceAreJoinedByLevel() {
        let roads = [[(-60.0, 0.0), (0, 0), (60, 0)], [(0, -60), (0, 0), (0, 60)], [(-60, -60), (0, 0), (60, 60)]]
        XCTAssertEqual(nodes(laid(roads)), [DoubledNode(gone: 5, kept: 2), DoubledNode(gone: 8, kept: 2)])
        var network = laid(roads + [[(-60, 60), (0, 0), (60, -60)]])
        network.level = [0, 6, 6, 0]
        XCTAssertEqual(nodes(network), [DoubledNode(gone: 11, kept: 2), DoubledNode(gone: 8, kept: 5)])
    }

    /// More than a lane of ways has.
    func testNoneIsMissedAmongManyRoads() {
        var roads: [[(Double, Double)]] = []
        for i in 0..<300 {
            for j in 0..<60 {
                let (x, y) = (Double(i) * 30, Double(j) * 30)
                roads.append([(x - 9, y), (x, y), (x + 9, y)])
                if i % 7 == j % 7 { roads.append([(x, y - 9), (x, y), (x, y + 9)]) }
            }
        }
        XCTAssertGreaterThan(roads.count, RoadNetwork.waysPerLane)
        let network = laid(roads), found = nodes(network)
        XCTAssertEqual(found.count, roads.count - 300 * 60)
        XCTAssertEqual(found.map(\.kept), found.map(\.kept).sorted())
    }
}
