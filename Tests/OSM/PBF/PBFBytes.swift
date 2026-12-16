@testable import kmap

/// Blocks made field by field, not by the writer of blocks.
enum PBFBytes {
    static func rawBlob(kind: String, payload: [UInt8]) -> [UInt8] {
        blob(kind: kind) { $0.bytesField(PBFSchema.blobRaw, payload) }
    }

    /// With any fields.
    static func blob(kind: String, _ fill: (inout ProtoWriter) -> Void) -> [UInt8] {
        var blob = ProtoWriter()
        fill(&blob)
        var header = ProtoWriter()
        header.stringField(PBFSchema.blobHeaderKind, kind)
        header.varintField(PBFSchema.blobHeaderSize, Int64(blob.bytes.count))
        return framed(header: header.bytes) + blob.bytes
    }

    static func framed(header: [UInt8]) -> [UInt8] {
        var big = UInt32(header.count).bigEndian
        var out: [UInt8] = []
        withUnsafeBytes(of: &big) { out.append(contentsOf: $0) }
        return out + header
    }

    /// A block of 1 group with several kinds of objects, which some tools write. In degrees.
    static func mixedBlock(
        nodes: [(id: Int64, lat: Double, lon: Double)],
        ways: [(id: Int64, refs: [Int64])],
        relations: [Int64] = [],
        relationTags: [(String, String)] = []
    ) -> [UInt8] {
        func deltas(_ values: [Int64]) -> [UInt8] {
            var w = ProtoWriter()
            var previous: Int64 = 0
            for value in values {
                w.zigzag(value &- previous)
                previous = value
            }
            return w.bytes
        }
        var block = ProtoWriter()
        block.message(PBFSchema.stringTable) { table in
            table.stringField(PBFSchema.stringEntry, "")
            for (key, value) in relationTags {
                table.stringField(PBFSchema.stringEntry, key)
                table.stringField(PBFSchema.stringEntry, value)
            }
        }
        block.message(PBFSchema.primitiveGroup) { group in
            if !nodes.isEmpty {
                group.message(PBFSchema.groupDense) { dense in
                    dense.bytesField(PBFSchema.denseID, deltas(nodes.map(\.id)))
                    dense.bytesField(PBFSchema.denseLat, deltas(nodes.map { Int64(($0.lat * 1e7).rounded()) }))
                    dense.bytesField(PBFSchema.denseLon, deltas(nodes.map { Int64(($0.lon * 1e7).rounded()) }))
                }
            }
            for way in ways {
                group.message(PBFSchema.groupWays) { out in
                    out.varintField(PBFSchema.elementID, way.id)
                    out.bytesField(PBFSchema.wayRefs, deltas(way.refs))
                }
            }
            for relation in relations {
                group.message(PBFSchema.groupRelations) { out in
                    out.varintField(PBFSchema.elementID, relation)
                    if !relationTags.isEmpty {
                        out.bytesField(PBFSchema.elementKeys, relationTags.indices.map { UInt8(1 + 2 * $0) })
                        out.bytesField(PBFSchema.elementVals, relationTags.indices.map { UInt8(2 + 2 * $0) })
                    }
                }
            }
        }
        return block.bytes
    }
}
