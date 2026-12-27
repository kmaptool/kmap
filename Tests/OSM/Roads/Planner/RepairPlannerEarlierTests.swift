import XCTest

@testable import kmap

/// A region planned after the one before, whose repairs change the same nodes.
final class RepairPlannerEarlierTests: RepairPlannerTestCase {
    private func merge(
        _ gone: Int64,
        into kept: Int64,
        isBarrier: Bool = false,
        of ways: [[Int64]] = []
    ) -> RepairChange {
        var change = RepairChange(end: kept)
        change.merge = RepairMerge(gone: gone, kept: kept, isBarrier: isBarrier, ways: ways)
        change.links = [(gone, kept, 0)]
        return change
    }

    func testAnEndJudgedBeforeIsLeftAsItIs() {
        for (judged, ends) in [([3], []), ([2, 4], [3])] as [([Int64], [Int64])] {
            let plan = plan(shortOfARoad, judged: judged)
            XCTAssertEqual(plan.changes.map(\.end), ends)
            XCTAssertEqual(plan.decisions.count, ends.count)
        }
        // Nor is it a partner of another end.
        let facing = laid([[(-60, 0), (0, 0)], [(2, 0), (60, 0)]])
        XCTAssertEqual(plan(facing, judged: [3]).merges, [:])
        XCTAssertEqual(plan(facing).merges.count, 1)
    }

    /// A way from node 9 to node 1 is only in the extract before.
    func testAWayOfAnotherExtractIsNotFolded() {
        let network = laid([[(0, 0), (-60, 0)], [(4, 0), (60, 0)]])
        XCTAssertEqual(plan(network, earlier: [merge(1, into: 9)]).merges.count, 2)
        let folded = plan(network, earlier: [merge(1, into: 9, of: [[3, 9], [1, 2]])])
        XCTAssertEqual(folded.merges, [1: 9])
    }

    /// Beside a barrier of this one both stay.
    func testABarrierOfAnotherExtractIsKept() {
        var network = laid([[(0, 0), (-60, 0)], [(4, 0), (60, 0)]])
        network.barriers = [3]
        for isBarrier in [true, false] {
            let result = plan(network, earlier: [merge(1, into: 9, isBarrier: isBarrier)])
            XCTAssertEqual(result.merges, isBarrier ? [1: 9] : [1: 3, 9: 3], "\(isBarrier)")
            XCTAssertEqual(result.inserts.values.flatMap { $0 }.map(\.node), isBarrier ? [3] : [], "\(isBarrier)")
        }
        network.barriers = []
        XCTAssertEqual(plan(network, earlier: [merge(1, into: 9, isBarrier: true)]).merges, [1: 9, 3: 9])
    }

    /// Nodes 2 and 5 are 1 crossing. The region before moved a node, or merged it into a barrier.
    func testACrossingIsJoinedToWhatIsFixed() {
        let network = laid([[(-60, 0), (0, 0), (60, 0)], [(0, -60), (0, 0), (0, 60)]])
        func merges(_ earlier: [RepairChange]) -> [Int64: Int64] {
            plan(network, earlier: earlier, onePlace: OnePlace(doubled: [DoubledNode(gone: 5, kept: 2)])).merges
        }
        func moved(_ node: Int64) -> RepairChange {
            var change = RepairChange(end: node)
            change.move = (node: node, lat: network.lat[1], lon: network.lon[1])
            return change
        }
        XCTAssertEqual(merges([]), [5: 2])
        XCTAssertEqual(merges([moved(2)]), [5: 2])
        XCTAssertEqual(merges([moved(5)]), [2: 5])
        XCTAssertEqual(merges([moved(2), moved(5)]), [:])
        XCTAssertEqual(merges([merge(5, into: 9, isBarrier: true)]), [5: 9, 2: 9])
        XCTAssertEqual(merges([merge(5, into: 9, isBarrier: true), moved(2)]), [5: 9])
        XCTAssertEqual(merges([merge(5, into: 9, isBarrier: true), merge(2, into: 8, isBarrier: true)]), [5: 9, 2: 8])
    }

    func testAnEndPutIntoALineBeforeIsANodeOfIt() throws {
        let first = plan(shortOfARoad), again = plan(shortOfARoad, earlier: first.changes)
        XCTAssertEqual(first.changes.count, 1)
        XCTAssertEqual(again.counts, [.sameNode: 1])
        XCTAssertTrue(again.changes.isEmpty)
        XCTAssertEqual(Set(again.moves.keys), Set(first.moves.keys), "it is moved here too")
    }

    /// The plan before has its places from -180 to 180, and the network goes on past 180.
    func testThePlacesOfAnotherExtractAreOnTheSideOfTheNetwork() throws {
        var network = shortOfARoad
        for at in network.lon.indices { network.lon[at] += 147 }
        network.cut = LongitudeCut(of: [179.9, -179.9])
        let first = plan(network), again = plan(network, earlier: first.changes)
        XCTAssertEqual(try XCTUnwrap(first.changes.first?.move).lon, -179.999, accuracy: 1e-6)
        XCTAssertEqual(try XCTUnwrap(again.inserts[0]?.first).at.lon, 180.001, accuracy: 1e-6)
    }

    /// The extract is of another day, and its road has a node more.
    func testANodeIsNotPutIntoASegmentThatThisExtractLacks() {
        let first = plan(laid([[(-60, 0), (60, 0)], [(20, 0), (20, -60)]]))
        XCTAssertEqual(first.changes.first?.inserts.count, 1)
        for (road, count) in [([(-60, 0), (60, 0)], 1), ([(-60, 0), (0, 9), (60, 0)], 0)] as [([(Double, Double)], Int)]
        {
            var network = laid([road, [(20, 0), (20, -60)]])
            network.refs = (road.count == 2 ? [1, 2] : [1, 9, 2]) + [3, 4]
            XCTAssertEqual(plan(network, earlier: first.changes, judged: [3]).inserts[0]?.count ?? 0, count)
        }
    }

    /// The region before put the end into its road, which this extract lacks.
    func testAnEndPutInWhereItIsStaysThere() {
        let first = plan(laid([[(-60, 0), (60, 0)], [(0, 0), (0, -60)]]))
        XCTAssertEqual(first.changes.map(\.end), [3])
        XCTAssertTrue(first.moves.isEmpty)
        var network = laid([[(500, 500), (560, 500)], [(0, 0), (0, -60)], [(0, 4), (0, 60)]])
        network.wayID[0] = 77
        network.refs.replaceSubrange(0..<2, with: [901, 902])
        XCTAssertEqual(plan(network).moves.count, 1)
        let next = plan(network, earlier: first.changes)
        let place = next.moves[next.standing(3)].map(metres) ?? (east: 0, north: 0)
        XCTAssertEqual(place.north, 0, accuracy: 0.01)
    }
}
