import XCTest

@testable import kmap

final class RepairEditsTests: RepairPlannerTestCase {
    /// 157 m from west to east at 60 deg north, where a degree of longitude is half one of
    /// latitude.
    private let road = PlannerLine(id: 1, points: [(60, 33), (60, 33.002828)])

    /// A road from the north that ends 2 m short of `along` of the other.
    private func side(_ id: Int64, along: Double) -> PlannerLine {
        let lon = 33 + 0.002828 * along
        return PlannerLine(id: id, points: [(60 + 2 * metre, lon), (60.001, lon)])
    }

    /// Way 3 comes to the road before way 2 does.
    func testTheEndsAtASegmentAreInTheOrderAlongIt() throws {
        let inserts = plan(network([road, side(2, along: 0.7), side(3, along: 0.2)])).inserts
        let onRoad = try XCTUnwrap(inserts[0]).sorted { $0.place < $1.place }
        XCTAssertEqual(onRoad.map(\.node), [5, 3])
        for (insert, along) in zip(onRoad, [0.2, 0.7]) {
            guard case .at(let place) = insert.place else { return XCTFail("\(insert.place)") }
            XCTAssertEqual(place, along, accuracy: 0.001)
        }
    }

    /// A 3rd node would be of no use to them.
    func testRoadsThatEachHaveANodeInThePlaceGetNoOther() {
        let network = laid([[(-60, 0), (0.03, 0)], [(0, 60), (0, -0.03)]])
        var edits = RepairEdits(network: network, graph: LocalGraph(network: network, around: []), firstID: 100)
        edits.join(RoadCrossing(first: (0, 0), other: (1, 2), place: (network.lat[0], network.lon[2])))
        XCTAssertTrue(edits.plan.changes.isEmpty)
        XCTAssertTrue(edits.placed.isEmpty)
    }

    func testALinkIsAsLongAsItsGround() throws {
        let network = network([road, side(2, along: 0.25)])
        let (found, _) = LooseEndSearch(network: network, limit: 5).candidates()
        let gap = try XCTUnwrap(RepairGap(try XCTUnwrap(found.first), in: network, after: RepairPlan()))
        var edits = RepairEdits(
            network: network,
            graph: LocalGraph(network: network, around: found.map(\.end)),
            firstID: 100
        )
        XCTAssertNil(edits.graph.detour(from: 3, to: (1, 1), cap: 400))
        edits.attach(gap)
        let whole = 0.002828 / metre / 2
        XCTAssertEqual(try XCTUnwrap(edits.graph.detour(from: 3, to: (1, 1), cap: 400)), whole / 4, accuracy: 0.1)
        XCTAssertEqual(try XCTUnwrap(edits.graph.detour(from: 3, to: (2, 2), cap: 400)), whole * 3 / 4, accuracy: 0.1)
    }

    private func edits(_ network: RoadNetwork) throws -> (edits: RepairEdits, gaps: [RepairGap]) {
        let (found, _) = LooseEndSearch(network: network, limit: 5).candidates()
        let edits = RepairEdits(
            network: network,
            graph: LocalGraph(network: network, around: found.map(\.end), limit: 5),
            firstID: 100
        )
        return (edits, try found.map { try XCTUnwrap(RepairGap($0, in: network, after: edits.plan)) })
    }

    /// Not where it would have been moved to.
    func testAFixedEndIsPutInWhereItStands() throws {
        var (edits, gaps) = try edits(network([road, side(2, along: 0.5)]))
        let gap = try XCTUnwrap(gaps.first)
        edits.plan.moves[gap.ref] = (60, 33 + 0.002828 * 0.51)
        edits.attach(try XCTUnwrap(RepairGap(gap.candidate, in: edits.network, after: edits.plan)))
        guard case .at(let along) = edits.plan.inserts[0]?.first?.place else { return XCTFail("not put in") }
        XCTAssertEqual(along, 0.51, accuracy: 0.001)
    }

    func testAnEndPutIntoALineIsNoGapToIt() throws {
        var (edits, gaps) = try edits(network([road, side(2, along: 0.5)]))
        let gap = try XCTUnwrap(gaps.first)
        edits.attach(gap)
        XCTAssertNil(RepairGap(gap.candidate, in: edits.network, after: edits.plan))
    }

    func testEachNewNodeHasAnIDOfItsOwn() throws {
        var (edits, gaps) = try edits(network([road, side(2, along: 0.7), side(3, along: 0.2)]))
        XCTAssertEqual(gaps.count, 2)
        for gap in gaps { edits.extend(gap) }
        XCTAssertEqual(Set(edits.plan.inserts[0, default: []].map(\.node)).count, 2)
    }

    /// Or the next end in the row would be joined over the same ground.
    func testALengthenedWayIsARouteToTheOther() throws {
        for along in [0.5, 1] {
            var (edits, gaps) = try edits(network([road, side(2, along: along)]))
            let gap = try XCTUnwrap(gaps.first)
            XCTAssertFalse(edits.hasWayRound(gap))
            edits.extend(gap)
            XCTAssertTrue(edits.hasWayRound(gap), "\(along)")
            XCTAssertFalse(edits.isFree(gap.ref), "a later merge would move it off its obstacle")
        }
    }
}
