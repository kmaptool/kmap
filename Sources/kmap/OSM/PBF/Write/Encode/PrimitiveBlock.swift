import Foundation

enum PrimitiveBlock {
    /// A limit of kmap: the format limits only the size.
    static let mostElements = 16_000

    static func isFull(elements: Int, bytes: Int) -> Bool {
        elements >= mostElements || bytes >= PBFSchema.usualUncompressedBlob
    }

    static func blob(strings: borrowing StringTable, group: borrowing ProtoWriter) -> BlobPiece {
        var table = ProtoWriter(capacity: strings.size)
        for word in strings.words { table.stringField(PBFSchema.stringEntry, word) }
        var block = ProtoWriter(
            capacity: ProtoWriter.size(ofField: table.count) + ProtoWriter.size(ofField: group.count)
        )
        block.bytesField(PBFSchema.stringTable, table)
        block.bytesField(PBFSchema.primitiveGroup, group)
        return .toCompress(kind: PBFSchema.dataBlob, payload: block.bytes)
    }
}
