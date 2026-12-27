import XCTest

@testable import kmap

final class RewriteBlockTests: BlockTestCase {
    func testAnEmptyBlockHoldsNothing() {
        let b = decode(block())
        XCTAssertFalse(b.hasNodes)
        XCTAssertFalse(b.hasWays)
        XCTAssertFalse(b.hasRelations)
    }

    func testRelationsAreNoticedButNotDecoded() {
        let b = decode(block(relations: 3))
        XCTAssertTrue(b.hasRelations)
        XCTAssertFalse(b.hasNodes)
        XCTAssertFalse(b.hasWays)
    }

    func testNodesAndWaysCanShareABlock() {
        let b = decode(
            block(
                nodes: [RawNode(id: 1, lat: 0, lon: 0)],
                ways: [RawWay(id: 2, refs: [1])]
            )
        )
        XCTAssertTrue(b.hasNodes)
        XCTAssertTrue(b.hasWays)
    }

    /// Fewer roles than members, and a role and tags outside the strings.
    func testADamagedRelationIsReadWithEmptyStrings() throws {
        var w = ProtoWriter()
        w.message(PBFSchema.stringTable) { table in
            for word in ["", "type", "route"] { table.stringField(PBFSchema.stringEntry, word) }
        }
        w.message(PBFSchema.primitiveGroup) { group in
            group.message(PBFSchema.groupRelations) { relation in
                relation.varintField(PBFSchema.elementID, 7)
                relation.bytesField(PBFSchema.elementKeys, packedPlain([1, -1]))
                relation.bytesField(PBFSchema.elementVals, packedPlain([2, 90]))
                relation.bytesField(PBFSchema.memberRoles, packedPlain([-3, 1]))
                relation.bytesField(PBFSchema.memberIDs, packedZigzag([5, 1, 1]))
                relation.bytesField(PBFSchema.memberKinds, packedPlain([1, 0, 1]))
            }
        }
        var buffers = DecodeBuffers()
        let rebuilder = BlockRebuilder(
            tables: RewriteTables(),
            labels: LabelRules(dropsRepeatedDescriptions: true)
        )
        let block = try w.withUnsafeBytes {
            try RewriteBlock($0, buffers: &buffers, for: rebuilder)
        }
        let run = block.relations
        XCTAssertEqual(run.rows.map(\.id), [7])
        XCTAssertEqual(run.members.map(\.ref), [5, 6, 7])
        XCTAssertEqual(run.members.map { run.strings[Int($0.role)] }, ["", "type", ""])
        XCTAssertEqual(run.pairs(at: 0).map { [$0.0, $0.1] }, [["type", "route"], ["", ""]])
    }
}
