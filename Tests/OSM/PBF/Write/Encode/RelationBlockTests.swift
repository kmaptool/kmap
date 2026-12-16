import XCTest

@testable import kmap

final class RelationBlockTests: PBFTestCase {
    func testAMemberKindOutOfRangeIsWrittenWithoutATrap() throws {
        let out = try roundTrip { writer in
            writer.relations([
                PBFRelation(id: 1, members: [.init(kind: -1, ref: 5, role: "")], tags: [])
            ])
        }
        XCTAssertEqual(out.relations.first?.kinds, [-1])
    }

    func testRelationMembersKeepTheirKindIDAndRole() throws {
        let members = [
            PBFMember(kind: 0, ref: 100, role: "admin_centre"),
            PBFMember(kind: 1, ref: 200, role: "outer"),
            PBFMember(kind: 2, ref: 300, role: "")
        ]
        let out = try roundTrip { writer in
            writer.relations([
                PBFRelation(
                    id: 9,
                    members: members,
                    tags: [("type", "multipolygon")]
                )
            ])
        }
        XCTAssertEqual(out.relations.count, 1)
        XCTAssertEqual(out.relations[0].kinds, [0, 1, 2])
        XCTAssertEqual(out.relations[0].ids, [100, 200, 300])
        XCTAssertEqual(out.relations[0].roles, ["admin_centre", "outer", ""])
        XCTAssertEqual(out.relations[0].tags.map(\.1), ["multipolygon"])
    }

    func testARelationWithNoMembersStillCarriesItsTags() throws {
        let out = try roundTrip { writer in
            writer.relations([
                PBFRelation(
                    id: 1,
                    members: [],
                    tags: [("type", "route")]
                )
            ])
        }
        XCTAssertEqual(out.relations[0].ids, [])
        XCTAssertEqual(out.relations[0].tags.map(\.1), ["route"])
    }

    func testARunIsCutWhereTheRelationsThemselvesAre() throws {
        let count = Int64(PrimitiveBlock.mostElements) + 30
        var relations: [PBFRelation] = []
        var run = RelationRun()
        for id in 1...count {
            relations.append(PBFRelation(id: id, members: [], tags: [("type", "route \(id % 5)")]))
            run.add("type", "route \(id % 5)")
            run.append(id)
        }
        XCTAssertEqual(BlockCutter.blobs(RelationBlock.self, of: [(run, 0..<run.count)]).count, 2)
        XCTAssertEqual(try bytes("a.pbf") { $0.relations(run) }, try bytes("b.pbf") { $0.relations(relations) })
        XCTAssertEqual(try read(path("a.pbf")).relations.last?.tags[0].1, "route \(count % 5)")
    }

    func testTheIDsOfMembersAtBothEndsOfTheRangeAreWrittenWithoutATrap() throws {
        let ids: [Int64] = [.max, .min, .max, 0]
        let out = try roundTrip { writer in
            writer.relations([PBFRelation(id: 1, members: ids.map { .init(kind: 1, ref: $0, role: "") }, tags: [])])
        }
        XCTAssertEqual(out.relations.first?.ids, ids)
    }
}
