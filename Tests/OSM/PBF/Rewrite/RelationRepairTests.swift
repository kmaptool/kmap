import XCTest

@testable import kmap

final class RelationRepairTests: XCTestCase {
    private func members(_ members: [PBFMember], _ tables: RewriteTables) -> [Int64]? {
        let run = RelationRun([PBFRelation(id: 1, members: members, tags: [("type", "restriction")])])
        return RelationRepair(tables: tables).members(of: run, 0)?.map(\.ref)
    }

    private func member(_ kind: OSMMemberKind, _ ref: Int64, _ role: String) -> PBFMember {
        PBFMember(kind: kind.rawValue, ref: ref, role: role)
    }

    func testTheCrossingOfARestrictionFollowsAMerge() {
        for role in ["via", "junction"] {
            let turn = [member(.way, 5, "from"), member(.node, 5, role), member(.way, 7, "to")]
            XCTAssertEqual(members(turn, RewriteTables(merges: [5: 2])), [5, 2, 7], role)
            XCTAssertNil(members(turn, RewriteTables(merges: [7: 2])), "a way and a node may have 1 id")
            XCTAssertNil(members(turn, RewriteTables()))
            XCTAssertNil(members([member(.way, 5, role)], RewriteTables(merges: [5: 2])), "a way may be the \(role)")
        }
    }

    /// The node has its tags still.
    func testAThingInTheSamePlaceStaysItself() {
        for role in ["stop", "", "entrance"] {
            XCTAssertNil(members([member(.node, 5, role)], RewriteTables(merges: [5: 2])), role)
        }
    }
}
