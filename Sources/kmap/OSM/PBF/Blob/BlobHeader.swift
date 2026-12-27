import Foundation

struct BlobHeader {
    private(set) var kind = ""
    /// Up to `Int.max`: adding to it may overflow.
    private(set) var size = 0

    /// Nil where it is damaged.
    init?(_ bytes: UnsafeRawBufferPointer) {
        var reader = ProtoReader(bytes)
        while let field = reader.nextField() {
            switch field.number {
            case PBFSchema.blobHeaderKind:
                kind = String(decoding: reader.lengthDelimited(wire: field.wire), as: UTF8.self)
            case PBFSchema.blobHeaderSize: size = Int(clamping: reader.varint(wire: field.wire))
            default: reader.skip(wire: field.wire)
            }
        }
        if reader.isDamaged { return nil }
    }
}
