import Foundation

enum BlobPiece: Sendable {
    case copied(header: [UInt8], blob: [UInt8])
    case toCompress(kind: String, payload: [UInt8])
}
