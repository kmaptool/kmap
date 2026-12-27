import Foundation

struct BlobPayload {
    private var raw: UnsafeRawBufferPointer?
    private var deflated: UnsafeRawBufferPointer?
    private var plainSize = 0

    init(_ blob: UnsafeRawBufferPointer) throws {
        var reader = ProtoReader(blob)
        while let field = reader.nextField() {
            switch field.number {
            case PBFSchema.blobRaw: raw = reader.lengthDelimited(wire: field.wire)
            case PBFSchema.blobRawSize: plainSize = Int(clamping: reader.varint(wire: field.wire))
            case PBFSchema.blobDeflated: deflated = reader.lengthDelimited(wire: field.wire)
            case PBFSchema.blobLzma: throw PBFError.unsupportedCompression("lzma")
            case PBFSchema.blobBzip2: throw PBFError.unsupportedCompression("bzip2")
            case PBFSchema.blobLz4: throw PBFError.unsupportedCompression("lz4")
            case PBFSchema.blobZstd: throw PBFError.unsupportedCompression("zstd")
            default: reader.skip(wire: field.wire)
            }
        }
        if reader.isDamaged { throw PBFError.truncated("a blob") }
    }

    /// Returns the number of bytes.
    func inflate(into scratch: inout [UInt8]) throws -> Int {
        if let raw {
            if scratch.count < raw.count { scratch = [UInt8](repeating: 0, count: raw.count) }
            _ = scratch.withUnsafeMutableBytes { raw.copyBytes(to: $0) }
            return raw.count
        }
        guard let deflated, plainSize > 0 else { throw PBFError.truncated("a blob payload") }
        // Before it is allocated.
        guard plainSize <= PBFSchema.maxUncompressedBlob else { throw PBFError.oversized(plainSize) }
        if scratch.count < plainSize { scratch = [UInt8](repeating: 0, count: plainSize) }
        do {
            try scratch.withUnsafeMutableBufferPointer { out in
                try Deflate.inflate(
                    deflated,
                    into: UnsafeMutableBufferPointer(rebasing: out[0..<plainSize]),
                    expecting: plainSize
                )
            }
        } catch {
            throw PBFError.corrupt
        }
        return plainSize
    }
}
