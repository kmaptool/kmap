import Foundation

enum DenseNodes {
    static func decode<Sink: OSMSink>(
        _ bytes: UnsafeRawBufferPointer,
        block: OSMBlock,
        into sink: inout Sink,
        buffers: inout DecodeBuffers
    ) throws {
        try read(bytes, into: &buffers)
        if Sink.readsEdits { try readEdits(bytes, into: &buffers.edits) }
        let tags = buffers.tags.storage
        let tagCount = buffers.tags.count
        let noTags = ArraySlice<Int32>()
        let idCount = buffers.ids.count
        var edits = buffers.edits.slice, edit: Int64 = 0
        buffers.ids.storage.withUnsafeBufferPointer { ids in
            buffers.lats.storage.withUnsafeBufferPointer { lats in
                buffers.lons.storage.withUnsafeBufferPointer { lons in
                    var id: Int64 = 0, lat: Int64 = 0, lon: Int64 = 0, cursor = 0
                    for i in 0..<idCount {
                        id &+= ids[i]
                        lat &+= lats[i]
                        lon &+= lons[i]
                        let run = tagRun(tags, count: tagCount, from: &cursor)
                        if Sink.readsEdits {
                            let step = edits.popFirst()
                            edit &+= step ?? 0
                            sink.edited(step.map { _ in block.seconds(edit) })
                        }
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

    /// The message of a block without nodes may be there too.
    static func areIn(_ bytes: UnsafeRawBufferPointer) -> Bool {
        var reader = ProtoReader(bytes)
        while let field = reader.nextField() {
            guard field.number == PBFSchema.denseID else {
                reader.skip(wire: field.wire)
                continue
            }
            if !reader.packed(wire: field.wire).isEmpty { return true }
        }
        return false
    }

    private static func read(
        _ bytes: UnsafeRawBufferPointer,
        into buffers: inout DecodeBuffers
    ) throws {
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
        let count = buffers.ids.count
        guard !reader.isDamaged, buffers.lats.count == count, buffers.lons.count == count else {
            throw PBFError.unreadableBlock
        }
    }

    /// In a pass of its own: `read` is a hot path of every split.
    private static func readEdits(_ bytes: UnsafeRawBufferPointer, into edits: inout ReusedBuffer<Int64>) throws {
        edits.removeAll()
        var reader = ProtoReader(bytes)
        while let field = reader.nextField() {
            guard field.number == PBFSchema.denseInfo else {
                reader.skip(wire: field.wire)
                continue
            }
            var info = ProtoReader(reader.lengthDelimited(wire: field.wire))
            while let field = info.nextField() {
                if field.number == PBFSchema.infoDate {
                    PackedVarints.zigzag(info.packed(wire: field.wire), into: &edits)
                } else {
                    info.skip(wire: field.wire)
                }
            }
            if info.isDamaged { throw PBFError.unreadableBlock }
        }
        if reader.isDamaged { throw PBFError.unreadableBlock }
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
