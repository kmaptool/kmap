import Foundation

/// A message that does not read is refused. The numbers are not checked, only kept from trapping: a
/// damaged one gives a wrong id or place.
enum BlockDecoder {
    /// Returns every part in the block, wanted or not.
    @discardableResult
    static func decode<Sink: OSMSink>(
        _ bytes: UnsafeRawBufferPointer,
        into sink: inout Sink,
        buffers: inout DecodeBuffers
    ) throws -> OSMParts {
        let frame = try BlockFrame(bytes)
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
            if field.number == PBFSchema.groupNodes {
                throw field.wire == Wire.lengthDelimited ? PBFError.plainNodes : .unreadableBlock
            }
            guard let part = part(of: field.number) else {
                reader.skip(wire: field.wire)
                continue
            }
            sink.sawGroup(part)
            // Before the test of what is wanted: a message cut short is refused, wanted or not.
            let bytes = reader.lengthDelimited(wire: field.wire)
            if reader.isDamaged { throw PBFError.unreadableBlock }
            if part != .nodes || DenseNodes.areIn(bytes) { held.insert(part) }
            guard wanted.contains(part) else { continue }
            switch part {
            case .nodes: try DenseNodes.decode(bytes, block: block, into: &sink, buffers: &buffers)
            case .ways: try decodeWay(bytes, block: block, into: &sink, buffers: &buffers)
            default: try decodeRelation(bytes, block: block, into: &sink, buffers: &buffers)
            }
        }
        if reader.isDamaged { throw PBFError.unreadableBlock }
        return held
    }

    private static func decodeWay<Sink: OSMSink>(
        _ bytes: UnsafeRawBufferPointer,
        block: OSMBlock,
        into sink: inout Sink,
        buffers: inout DecodeBuffers
    ) throws {
        var id: Int64 = 0, edit: Int64?
        buffers.refs.removeAll()
        buffers.keys.removeAll()
        buffers.values.removeAll()
        var reader = ProtoReader(bytes)
        while let field = reader.nextField() {
            switch field.number {
            case PBFSchema.elementID: id = Int64(bitPattern: reader.varint(wire: field.wire))
            case PBFSchema.elementInfo where Sink.readsEdits:
                edit = try date(in: reader.lengthDelimited(wire: field.wire)).map(block.seconds)
            case PBFSchema.elementKeys: PackedVarints.int32(reader.packed(wire: field.wire), into: &buffers.keys)
            case PBFSchema.elementVals: PackedVarints.int32(reader.packed(wire: field.wire), into: &buffers.values)
            case PBFSchema.wayRefs: PackedVarints.zigzagSums(reader.packed(wire: field.wire), into: &buffers.refs)
            default: reader.skip(wire: field.wire)
            }
        }
        if reader.isDamaged { throw PBFError.unreadableBlock }
        if Sink.readsEdits { sink.edited(edit) }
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
    ) throws {
        var id: Int64 = 0, edit: Int64?
        buffers.refs.removeAll()
        buffers.keys.removeAll()
        buffers.values.removeAll()
        buffers.kinds.removeAll()
        buffers.roles.removeAll()
        var reader = ProtoReader(bytes)
        while let field = reader.nextField() {
            switch field.number {
            case PBFSchema.elementID: id = Int64(bitPattern: reader.varint(wire: field.wire))
            case PBFSchema.elementInfo where Sink.readsEdits:
                edit = try date(in: reader.lengthDelimited(wire: field.wire)).map(block.seconds)
            case PBFSchema.elementKeys: PackedVarints.int32(reader.packed(wire: field.wire), into: &buffers.keys)
            case PBFSchema.elementVals: PackedVarints.int32(reader.packed(wire: field.wire), into: &buffers.values)
            case PBFSchema.memberRoles: PackedVarints.int32(reader.packed(wire: field.wire), into: &buffers.roles)
            case PBFSchema.memberIDs: PackedVarints.zigzagSums(reader.packed(wire: field.wire), into: &buffers.refs)
            case PBFSchema.memberKinds: PackedVarints.int32(reader.packed(wire: field.wire), into: &buffers.kinds)
            default: reader.skip(wire: field.wire)
            }
        }
        if reader.isDamaged { throw PBFError.unreadableBlock }
        if Sink.readsEdits { sink.edited(edit) }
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

    private static func date(in info: UnsafeRawBufferPointer) throws -> Int64? {
        var date: Int64?
        var reader = ProtoReader(info)
        while let field = reader.nextField() {
            if field.number == PBFSchema.infoDate {
                date = Int64(bitPattern: reader.varint(wire: field.wire))
            } else {
                reader.skip(wire: field.wire)
            }
        }
        if reader.isDamaged { throw PBFError.unreadableBlock }
        return date
    }
}
