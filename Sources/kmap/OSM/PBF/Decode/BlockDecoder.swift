import Foundation

/// Numbers are not checked, only kept from trapping: a damaged block gives wrong ids and places.
enum BlockDecoder {
    /// Returns every part in the block, wanted or not.
    @discardableResult
    static func decode<Sink: OSMSink>(
        _ bytes: UnsafeRawBufferPointer,
        into sink: inout Sink,
        buffers: inout DecodeBuffers
    ) throws -> OSMParts {
        let frame = BlockFrame(bytes)
        let block = frame.block
        sink.begin(block)
        let wanted = sink.wantedParts
        var held: OSMParts = []
        for group in frame.groups {
            held.formUnion(try decodeGroup(group, block: block, wanted: wanted, into: &sink, buffers: &buffers))
        }
        sink.end(block)
        return held
    }

    private static func part(of field: Int) -> OSMParts? {
        switch field {
        case PBFSchema.groupDense: return .nodes
        case PBFSchema.groupWays: return .ways
        case PBFSchema.groupRelations: return .relations
        default: return nil
        }
    }

    private static func decodeGroup<Sink: OSMSink>(
        _ group: UnsafeRawBufferPointer,
        block: OSMBlock,
        wanted: OSMParts,
        into sink: inout Sink,
        buffers: inout DecodeBuffers
    ) throws -> OSMParts {
        var held: OSMParts = []
        var reader = ProtoReader(group)
        while let field = reader.nextField() {
            // Skipping them would lose them silently.
            if field.number == PBFSchema.groupNodes { throw PBFError.plainNodes }
            guard let part = part(of: field.number) else {
                reader.skip(wire: field.wire)
                continue
            }
            held.insert(part)
            sink.sawGroup(part)
            guard wanted.contains(part) else {
                reader.skip(wire: field.wire)
                continue
            }
            let bytes = reader.lengthDelimited()
            switch part {
            case .nodes: DenseNodes.decode(bytes, block: block, into: &sink, buffers: &buffers)
            case .ways: decodeWay(bytes, block: block, into: &sink, buffers: &buffers)
            default: decodeRelation(bytes, block: block, into: &sink, buffers: &buffers)
            }
        }
        return held
    }

    private static func decodeWay<Sink: OSMSink>(
        _ bytes: UnsafeRawBufferPointer,
        block: OSMBlock,
        into sink: inout Sink,
        buffers: inout DecodeBuffers
    ) {
        var id: Int64 = 0
        buffers.refs.removeAll()
        buffers.keys.removeAll()
        buffers.values.removeAll()
        var reader = ProtoReader(bytes)
        while let field = reader.nextField() {
            switch field.number {
            case PBFSchema.elementID: id = Int64(bitPattern: reader.varint())
            case PBFSchema.elementKeys: PackedVarints.int32(reader.packed(wire: field.wire), into: &buffers.keys)
            case PBFSchema.elementVals: PackedVarints.int32(reader.packed(wire: field.wire), into: &buffers.values)
            case PBFSchema.wayRefs: PackedVarints.zigzagSums(reader.packed(wire: field.wire), into: &buffers.refs)
            default: reader.skip(wire: field.wire)
            }
        }
        sink.way(
            id: id,
            refs: buffers.refs.slice,
            keys: buffers.keys.slice,
            values: buffers.values.slice,
            block: block
        )
    }

    private static func decodeRelation<Sink: OSMSink>(
        _ bytes: UnsafeRawBufferPointer,
        block: OSMBlock,
        into sink: inout Sink,
        buffers: inout DecodeBuffers
    ) {
        var id: Int64 = 0
        buffers.refs.removeAll()
        buffers.keys.removeAll()
        buffers.values.removeAll()
        buffers.kinds.removeAll()
        buffers.roles.removeAll()
        var reader = ProtoReader(bytes)
        while let field = reader.nextField() {
            switch field.number {
            case PBFSchema.elementID: id = Int64(bitPattern: reader.varint())
            case PBFSchema.elementKeys: PackedVarints.int32(reader.packed(wire: field.wire), into: &buffers.keys)
            case PBFSchema.elementVals: PackedVarints.int32(reader.packed(wire: field.wire), into: &buffers.values)
            case PBFSchema.memberRoles: PackedVarints.int32(reader.packed(wire: field.wire), into: &buffers.roles)
            case PBFSchema.memberIDs: PackedVarints.zigzagSums(reader.packed(wire: field.wire), into: &buffers.refs)
            case PBFSchema.memberKinds: PackedVarints.int32(reader.packed(wire: field.wire), into: &buffers.kinds)
            default: reader.skip(wire: field.wire)
            }
        }
        sink.relation(
            id: id,
            memberKinds: buffers.kinds.slice,
            memberIDs: buffers.refs.slice,
            memberRoles: buffers.roles.slice,
            keys: buffers.keys.slice,
            values: buffers.values.slice,
            block: block
        )
    }
}
