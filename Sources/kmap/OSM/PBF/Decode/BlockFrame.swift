import Foundation

/// A PrimitiveBlock, its groups not decoded.
struct BlockFrame {
    private(set) var block = OSMBlock()
    private(set) var groups: [UnsafeRawBufferPointer] = []

    init(_ bytes: UnsafeRawBufferPointer) {
        var words: [UnsafeRawBufferPointer] = []
        var reader = ProtoReader(bytes)
        while let field = reader.nextField() {
            switch field.number {
            case PBFSchema.stringTable: Self.readStrings(reader.lengthDelimited(), into: &words)
            case PBFSchema.primitiveGroup: groups.append(reader.lengthDelimited())
            case PBFSchema.granularity: block.granularity = Int64(bitPattern: reader.varint())
            case PBFSchema.latOffset: block.latOffset = Int64(bitPattern: reader.varint())
            case PBFSchema.lonOffset: block.lonOffset = Int64(bitPattern: reader.varint())
            default: reader.skip(wire: field.wire)
            }
        }
        block.strings = StringPool(words)
    }

    private static func readStrings(_ bytes: UnsafeRawBufferPointer, into words: inout [UnsafeRawBufferPointer]) {
        var table = ProtoReader(bytes)
        while let entry = table.nextField() {
            if entry.number == PBFSchema.stringEntry {
                words.append(table.lengthDelimited())
            } else {
                table.skip(wire: entry.wire)
            }
        }
    }
}
