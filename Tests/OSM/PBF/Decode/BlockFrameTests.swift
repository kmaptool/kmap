import XCTest

@testable import kmap

final class BlockFrameTests: BlockTestCase {
    /// As from the usual tools: Info beside every element, and fields of later versions.
    func testEveryGroupIsReadWithItsOwnTagsPastUnknownFields() throws {
        var block = ProtoWriter()
        block.message(PBFSchema.stringTable) { table in
            table.stringField(PBFSchema.stringEntry, "")
            table.stringField(9, "unknown")
            for word in ["ref", "a", "b"] { table.stringField(PBFSchema.stringEntry, word) }
        }
        block.varintField(18, 1000)
        for (id, word) in [(Int64(1), UInt8(2)), (2, 3)] {
            block.message(PBFSchema.primitiveGroup) { group in
                group.message(PBFSchema.groupDense) { dense in
                    dense.bytesField(PBFSchema.denseID, packedZigzag([id]))
                    dense.bytesField(5, [1, 2, 3])
                    dense.bytesField(PBFSchema.denseLat, packedZigzag([10]))
                    dense.bytesField(PBFSchema.denseLon, packedZigzag([30]))
                    dense.bytesField(PBFSchema.denseKeysVals, [1, word, 0])
                }
            }
        }
        block.message(PBFSchema.primitiveGroup) { group in
            group.message(PBFSchema.groupWays) { way in
                way.varintField(PBFSchema.elementID, 10)
                way.bytesField(4, [8, 1, 16, 2])
                way.bytesField(PBFSchema.wayRefs, packedZigzag([1, 1]))
            }
        }
        block.message(PBFSchema.primitiveGroup) { group in
            group.message(PBFSchema.groupRelations) { relation in
                relation.varintField(PBFSchema.elementID, 20)
                relation.bytesField(4, [8, 1, 16, 2])
                relation.bytesField(PBFSchema.memberRoles, [2])
                relation.bytesField(PBFSchema.memberIDs, packedZigzag([10]))
                relation.bytesField(PBFSchema.memberKinds, [1])
            }
        }
        try write(rawBlob(kind: PBFSchema.dataBlob, payload: block.bytes), to: path())
        let found = try read(path())
        XCTAssertEqual(found.nodes.map(\.id), [1, 2])
        XCTAssertEqual(found.nodes.map { $0.tags.map(\.1) }, [["a"], ["b"]])
        XCTAssertEqual(found.ways.map(\.id), [10])
        XCTAssertEqual(found.ways.map(\.refs), [[1, 2]])
        XCTAssertEqual(found.relations.map(\.id), [20])
        XCTAssertEqual(found.relations.map(\.roles), [["a"]])
    }

    /// Protobuf adds the parts of a message written twice together.
    func testASecondStringTableGoesOnWithTheFirst() throws {
        var block = ProtoWriter()
        for words in [["", "ref"], ["a"]] {
            block.message(PBFSchema.stringTable) { table in
                for word in words { table.stringField(PBFSchema.stringEntry, word) }
            }
        }
        let strings = try block.bytes.withUnsafeBytes { try BlockFrame($0).block.strings.all() }
        XCTAssertEqual(strings, ["", "ref", "a"])
    }

    func testALongitudeOffsetMovesTheNodes() throws {
        try write(
            rawBlob(
                kind: "OSMData",
                payload: block(lonOffset: 1_000_000_000, nodes: [RawNode(id: 1, lat: 0, lon: 320_000_000)])
            ),
            to: path()
        )
        XCTAssertEqual(try read(path()).nodes[0].lon, 33, accuracy: 1e-9)
    }
}
