import Foundation

/// A PrimitiveBlock, its groups not decoded.
struct BlockFrame {
    private(set) var block = OSMBlock()
    private(set) var groups: [UnsafeRawBufferPointer] = []

    init(_ bytes: UnsafeRawBufferPointer) throws {
        var words: [UnsafeRawBufferPointer] = []
        var reader = ProtoReader(bytes)
        while let field = reader.nextField() {
            switch field.number {
            case PBFSchema.stringTable: try Self.readStrings(reader.lengthDelimited(wire: field.wire), into: &words)
            case PBFSchema.primitiveGroup: groups.append(reader.lengthDelimited(wire: field.wire))
            case PBFSchema.granularity: block.granularity = Int64(bitPattern: reader.varint(wire: field.wire))
            case PBFSchema.dateGranularity: block.dateGranularity = Int64(bitPattern: reader.varint(wire: field.wire))
            case PBFSchema.latOffset: block.latOffset = Int64(bitPattern: reader.varint(wire: field.wire))
            case PBFSchema.lonOffset: block.lonOffset = Int64(bitPattern: reader.varint(wire: field.wire))
            default: reader.skip(wire: field.wire)
            }
        }
        if reader.isDamaged { throw PBFError.unreadableBlock }
        block.strings = StringPool(words)
    }

    private static func readStrings(
        _ bytes: UnsafeRawBufferPointer,
        into words: inout [UnsafeRawBufferPointer]
    ) throws {
        var table = ProtoReader(bytes)
        while let entry = table.nextField() {
            if entry.number == PBFSchema.stringEntry {
                words.append(table.lengthDelimited(wire: entry.wire))
            } else {
                table.skip(wire: entry.wire)
            }
        }
        if table.isDamaged { throw PBFError.unreadableBlock }
    }
}
