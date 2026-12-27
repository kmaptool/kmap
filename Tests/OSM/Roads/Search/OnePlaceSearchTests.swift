import XCTest

@testable import kmap

final class OnePlaceSearchTests: RepairPlannerTestCase {
    /// By the node, the ways that it is on the line of.
    private func touching(_ network: RoadNetwork, outline: RegionOutline? = nil) -> [Int64: [Int32]] {
        let found = OnePlaceSearch(network: network, loose: LooseEnds(of: network), limit: 5, outline: outline).find()
        return Dictionary(grouping: found.touching) { network.refs[$0.point] }.mapValues { $0.map(\.line.way) }
    }

    /// The second road has no node there. That of the first is number 2.
    private func crossing(levels: [Int32] = [0, 0], apart: Double = 0) -> RoadNetwork {
        var network = laid([[(-60, 0), (apart, 0), (60, 0)], [(0, -60), (0, 60)]])
        network.level = levels
        return network
    }

    func testANodeOnTheLineOfAnotherRoadIsFound() {
        XCTAssertEqual(touching(crossing()), [2: [1]])
        XCTAssertEqual(touching(crossing(apart: 0.04)), [2: [1]])
        XCTAssertEqual(touching(crossing(apart: 0.06)), [:])
    }

    /// The node goes into the other road, and no new one is needed.
    func testARoadWithANodeInThePlaceIsNotCrossedAnew() {
        for (apart, count) in [(0.04, 0), (0.06, 1)] {
            let network = crossing(apart: apart)
            let found = OnePlaceSearch(network: network, loose: LooseEnds(of: network), limit: 5).find()
            XCTAssertEqual(found.crossings.count, count, "\(apart) m")
        }
    }

    func testABridgeIsNoCrossing() {
        XCTAssertEqual(touching(crossing(levels: [0, 6])), [:])
        XCTAssertEqual(touching(crossing(levels: [6, 6])), [2: [1]])
    }

    /// They are 1 node then, or stay 2.
    func testANodeInThePlaceOfAnotherIsNotOnALine() {
        let network = laid([[(-60, 0), (0, 0), (60, 0)], [(0, -60), (0, 0), (0, 60)]])
        XCTAssertEqual(touching(network), [:])
    }

    func testBarriersAndDeadEndsStay() {
        var gate = crossing(), dead = crossing()
        gate.barriers = [2]
        dead.noExit = [2]
        XCTAssertEqual(touching(gate), [:])
        XCTAssertEqual(touching(dead), [:])
    }

    /// The gate of the second road is by the node of the first.
    func testANodeByAGateOfTheLineStays() {
        var network = laid([[(-60, 0), (0, 0), (60, 0)], [(0, -60), (0, 0.5), (0, 60)]])
        XCTAssertEqual(touching(network), [2: [1]])
        network.barriers = [5]
        XCTAssertEqual(touching(network), [:])
    }

    func testALooseEndIsRepairedAsOne() {
        XCTAssertEqual(touching(laid([[(0, 0), (60, 0)], [(0, -60), (0, 60)]])), [:])
    }

    /// 2 roads end in it.
    func testAJointOnALineIsFoundOnce() {
        var network = laid([[(-60, 0), (0, 0)], [(0, 0), (60, 9)], [(0, -60), (0, 60)]])
        network.refs[2] = 2
        XCTAssertEqual(touching(network), [2: [2]])
    }

    func testANodeOfTheLineIsLeft() {
        XCTAssertEqual(touching(laid([[(-60, 0), (0, 0), (30, 30), (0, 60), (0, -60)]])), [:])
        var network = laid([[(-60, 0), (0, 0), (60, 0)], [(0, -60), (0, 60), (40, 60), (0, 0)]])
        network.refs[6] = 2
        XCTAssertEqual(touching(network), [:])
    }

    func testAPierOnARoadIsFoundAndAPierOnAPierIsNot() {
        let lines = [[(-60.0, 0.0), (0, 0), (60, 0)], [(0, -60), (0, 60)]]
        XCTAssertEqual(touching(laid([lines[1]], routes: [lines[0]])), [4: [0]])
        XCTAssertEqual(touching(laid([lines[0]], routes: [lines[1]])), [2: [1]])
        XCTAssertEqual(touching(laid([], routes: lines)), [:])
    }

    func testANodePastTheOutlineIsLeft() {
        XCTAssertEqual(touching(crossing(), outline: square(at: 0)), [2: [1]])
        XCTAssertEqual(touching(crossing(), outline: square(at: 40)), [:])
        let doubled = laid([[(-60, 0), (0, 0), (60, 0)], [(0, -60), (0, 0), (0, 60)]])
        for (east, count) in [(0.0, 1), (40, 0)] {
            let search = OnePlaceSearch(
                network: doubled,
                loose: LooseEnds(of: doubled),
                limit: 5,
                outline: square(at: east)
            )
            XCTAssertEqual(search.find().doubled.count, count)
        }
    }

    /// 18 m wide, with the middle so many metres to the east.
    private func square(at east: Double) -> RegionOutline {
        let (a, b) = (place((east - 9, -9)), place((east + 9, 9)))
        return RegionOutline(rings: [
            OutlineRing(points: [(a.lon, a.lat), (b.lon, a.lat), (b.lon, b.lat), (a.lon, b.lat)])
        ])
    }
}
