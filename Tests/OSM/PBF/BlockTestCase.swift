import XCTest

@testable import kmap

/// Blocks made field by field, not by the writer of blocks.
class BlockTestCase: PBFTestCase {
    func block(
        strings: [String] = [""],
        granularity: Int64? = nil,
        latOffset: Int64? = nil,
        lonOffset: Int64? = nil,
        nodes: [RawNode] = [],
        ways: [RawWay] = [],
        relations: Int = 0,
        rawKeysVals: [Int64]? = nil
    ) -> [UInt8] {
        var w = ProtoWriter()
        w.message(PBFSchema.stringTable) { table in
            for s in strings { table.stringField(PBFSchema.stringEntry, s) }
        }
        if let granularity { w.varintField(PBFSchema.granularity, granularity) }
        if let latOffset { w.varintField(PBFSchema.latOffset, latOffset) }
        if let lonOffset { w.varintField(PBFSchema.lonOffset, lonOffset) }

        w.message(PBFSchema.primitiveGroup) { group in
            if !nodes.isEmpty || rawKeysVals != nil {
                group.message(PBFSchema.groupDense) { dense in
                    dense.bytesField(PBFSchema.denseID, packedZigzag(deltas(nodes.map(\.id))))
                    dense.bytesField(PBFSchema.denseLat, packedZigzag(deltas(nodes.map(\.lat))))
                    dense.bytesField(PBFSchema.denseLon, packedZigzag(deltas(nodes.map(\.lon))))
                    if let rawKeysVals {
                        dense.bytesField(PBFSchema.denseKeysVals, packedPlain(rawKeysVals))
                    } else if nodes.contains(where: { !$0.tags.isEmpty }) {
                        var flat: [Int64] = []
                        for node in nodes {
                            for (k, v) in node.tags { flat.append(Int64(k)); flat.append(Int64(v)) }
                            flat.append(0)
                        }
                        dense.bytesField(PBFSchema.denseKeysVals, packedPlain(flat))
                    }
                }
            }
            for way in ways {
                group.message(PBFSchema.groupWays) { out in
                    out.varintField(PBFSchema.elementID, way.id)
                    if !way.tags.isEmpty {
                        out.bytesField(PBFSchema.elementKeys, packedPlain(way.tags.map { Int64($0.0) }))
                        out.bytesField(PBFSchema.elementVals, packedPlain(way.tags.map { Int64($0.1) }))
                    }
                    out.bytesField(PBFSchema.wayRefs, packedZigzag(deltas(way.refs)))
                }
            }
            for i in 0..<relations {
                group.message(PBFSchema.groupRelations) { out in out.varintField(1, Int64(i + 1)) }
            }
        }
        return w.bytes
    }

    func deltas(_ values: [Int64]) -> [Int64] {
        var out: [Int64] = []
        var previous: Int64 = 0
        for value in values {
            out.append(value &- previous)
            previous = value
        }
        return out
    }

    func packedZigzag(_ values: [Int64]) -> [UInt8] {
        var w = ProtoWriter()
        for value in values { w.zigzag(value) }
        return w.bytes
    }

    func packedPlain(_ values: [Int64]) -> [UInt8] {
        var w = ProtoWriter()
        for value in values { w.varint(UInt64(bitPattern: value)) }
        return w.bytes
    }

    func decode(_ bytes: [UInt8]) -> RewriteBlock { try! decodeChecked(bytes) }

    func decodeChecked(_ bytes: [UInt8]) throws -> RewriteBlock {
        var storage = bytes
        return try storage.withUnsafeMutableBytes { raw in
            var buffers = DecodeBuffers()
            return try RewriteBlock(
                UnsafeRawBufferPointer(raw),
                buffers: &buffers,
                for: BlockRebuilder(tables: RewriteTables(), labels: LabelRules())
            )
        }
    }
}
