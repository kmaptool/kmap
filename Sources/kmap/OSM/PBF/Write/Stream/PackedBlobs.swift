import Foundation

struct PackedBlobs: Sendable {
    private let pieces: [BlobPiece]
    /// Empty for a blob copied, or not worth compressing.
    private let bodies: [[UInt8]]

    init(_ pieces: [BlobPiece]) {
        self.pieces = pieces
        bodies = pieces.map { piece in
            if case .toCompress(_, let payload) = piece { return Deflate.deflate(payload) ?? [] }
            return []
        }
    }

    func write(to file: inout ProtoWriter) {
        for (piece, body) in zip(pieces, bodies) {
            switch piece {
            case .copied(let header, let blob):
                Self.write(header: header, to: &file)
                blob.withUnsafeBytes { file.append($0) }
            case .toCompress(let kind, let payload) where body.isEmpty:
                Self.write(header: kind, size: ProtoWriter.size(ofField: payload.count), to: &file)
                file.bytesField(PBFSchema.blobRaw, payload)
            case .toCompress(let kind, let payload):
                let size = 1 + ProtoWriter.size(of: UInt64(payload.count)) + ProtoWriter.size(ofField: body.count)
                Self.write(header: kind, size: size, to: &file)
                file.varintField(PBFSchema.blobRawSize, Int64(payload.count))
                file.bytesField(PBFSchema.blobDeflated, body)
            }
        }
    }

    private static func write(header kind: String, size: Int, to file: inout ProtoWriter) {
        var header = ProtoWriter()
        header.stringField(PBFSchema.blobHeaderKind, kind)
        header.varintField(PBFSchema.blobHeaderSize, Int64(size))
        write(header: header.bytes, to: &file)
    }

    private static func write(header: [UInt8], to file: inout ProtoWriter) {
        withUnsafeBytes(of: UInt32(header.count).bigEndian) { file.append($0) }
        header.withUnsafeBytes { file.append($0) }
    }
}
