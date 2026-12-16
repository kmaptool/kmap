import Foundation

struct BlobHeader {
    private(set) var kind = ""
    /// Up to `Int.max`: adding to it may overflow.
    private(set) var size = 0

    init(_ bytes: UnsafeRawBufferPointer) {
        var reader = ProtoReader(bytes)
        while let field = reader.nextField() {
            switch field.number {
            case PBFSchema.blobHeaderKind: kind = String(decoding: reader.lengthDelimited(), as: UTF8.self)
            case PBFSchema.blobHeaderSize: size = Int(clamping: reader.varint())
            default: reader.skip(wire: field.wire)
            }
        }
    }
}
