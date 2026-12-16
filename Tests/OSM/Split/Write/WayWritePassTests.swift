import XCTest

@testable import kmap

final class WayWritePassTests: XCTestCase {
    private func pass(isBucketed: Bool) -> WayWritePass {
        let nodes = NodeAreas(expecting: 4)
        nodes.table.append(ids: [1, 2, 3], values: [0, 2, AreaNames.outside])
        nodes.table.seal()
        var sets = TileSets()
        let both = sets.intern([0, 2])
        let plan = SplitPlan(wayTiles: [11: both], relationTiles: [20: both], sets: sets.packed())
        var pass = WayWritePass(
            nodes: nodes,
            plan: plan,
            plannedWays: IDFilter([11]),
            tiles: 3,
            isBucketed: isBucketed
        )
        let block = OSMBlock()
        pass.begin(block)
        // Way 12 starts beyond the map, and 13 is all beyond it.
        for (id, refs) in [(10, [1]), (11, [1, 2]), (12, [3, 2]), (13, [3, 9])] as [(Int64, [Int64])] {
            pass.way(id: id, refs: refs[...], keys: [], values: [], block: block)
        }
        for id in Int64(20)...21 {
            pass.relation(
                id: id,
                memberKinds: [1, 0],
                memberIDs: [10, 1],
                memberRoles: [],
                keys: [],
                values: [],
                block: block
            )
        }
        return pass
    }

    func testAWayGoesToThePlansTilesOrToItsFirstNodesByBucket() {
        var found: [Int: [Int64]] = [:]
        pass(isBucketed: true).buckets.forEachRun { found[$0] = $1.rows.map(\.id) }
        XCTAssertEqual(found, [0: [10, 11], 2: [11, 12]])
    }

    func testAWayGoesToTheSameTilesOneByOneForSeveralInputs() {
        let singles = pass(isBucketed: false).singles
        XCTAssertEqual(singles.map(\.way.id), [10, 11, 12])
        XCTAssertEqual(singles.map(\.target), [.one(0), .set(1), .one(2)])
    }

    func testOnlyAPlannedRelationIsWritten() {
        let relations = pass(isBucketed: true).relations
        XCTAssertEqual(relations.map(\.relation.id), [20])
        XCTAssertEqual(relations.map(\.set), [1])
        XCTAssertEqual(relations.first?.relation.members.map(\.ref), [10, 1])
        XCTAssertEqual(relations.first?.relation.members.map(\.role), ["", ""], "a role left out is empty")
    }
}
