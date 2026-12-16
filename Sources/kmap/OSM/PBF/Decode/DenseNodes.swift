import Foundation

enum DenseNodes {
    static func decode<Sink: OSMSink>(
        _ bytes: UnsafeRawBufferPointer,
        block: OSMBlock,
        into sink: inout Sink,
        buffers: inout DecodeBuffers
    ) {
        read(bytes, into: &buffers)
        let tags = buffers.tags.storage
        let tagCount = buffers.tags.count
        let latCount = buffers.lats.count, lonCount = buffers.lons.count
        let noTags = ArraySlice<Int32>()
        let idCount = buffers.ids.count
        buffers.ids.storage.withUnsafeBufferPointer { ids in
            buffers.lats.storage.withUnsafeBufferPointer { lats in
                buffers.lons.storage.withUnsafeBufferPointer { lons in
                    var id: Int64 = 0, lat: Int64 = 0, lon: Int64 = 0, cursor = 0
                    for i in 0..<idCount {
                        id &+= ids[i]
                        lat &+= i < latCount ? lats[i] : 0
                        lon &+= i < lonCount ? lons[i] : 0
                        let run = tagRun(tags, count: tagCount, from: &cursor)
                        // 2 calls: a choice of slices in 1 call would retain one for every node.
                        if run.isEmpty {
                            sink.node(
                                id: id,
                                lat: block.latitude(lat),
                                lon: block.longitude(lon),
                                tags: noTags,
                                block: block
                            )
                        } else {
                            sink.node(
                                id: id,
                                lat: block.latitude(lat),
                                lon: block.longitude(lon),
                                tags: tags[run],
                                block: block
                            )
                        }
                    }
                }
            }
        }
    }

    private static func read(_ bytes: UnsafeRawBufferPointer, into buffers: inout DecodeBuffers) {
        buffers.ids.removeAll()
        buffers.lats.removeAll()
        buffers.lons.removeAll()
        buffers.tags.removeAll()
        var reader = ProtoReader(bytes)
        while let field = reader.nextField() {
            switch field.number {
            case PBFSchema.denseID: PackedVarints.zigzag(reader.packed(wire: field.wire), into: &buffers.ids)
            case PBFSchema.denseLat: PackedVarints.zigzag(reader.packed(wire: field.wire), into: &buffers.lats)
            case PBFSchema.denseLon: PackedVarints.zigzag(reader.packed(wire: field.wire), into: &buffers.lons)
            case PBFSchema.denseKeysVals: PackedVarints.int32(reader.packed(wire: field.wire), into: &buffers.tags)
            default: reader.skip(wire: field.wire)
            }
        }
    }

    /// The tags of a node end with a 0. A last key without a value is dropped.
    @inline(__always)
    private static func tagRun(_ tags: [Int32], count: Int, from cursor: inout Int) -> Range<Int> {
        let start = cursor
        while cursor + 1 < count && tags[cursor] != 0 { cursor += 2 }
        let end = min(cursor, count)
        if cursor < count { cursor += 1 }
        return start..<end
    }
}
