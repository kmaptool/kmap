import Foundation

enum PBFBlobs {
    static func forEach(
        in file: UnsafeRawBufferPointer,
        _ body: (_ header: UnsafeRawBufferPointer, _ kind: String, _ blob: UnsafeRawBufferPointer) throws -> Void
    ) throws {
        // Even an empty map has a header blob.
        guard !file.isEmpty else { throw PBFError.empty }
        var at = 0
        while at + PBFSchema.lengthPrefix <= file.count {
            let length = headerLength(in: file, at: at)
            at += PBFSchema.lengthPrefix
            guard at + length <= file.count else { throw PBFError.truncated("a blob header") }
            let header = UnsafeRawBufferPointer(rebasing: file[at..<(at + length)])
            at += length

            // Without a kind, as in the zeros of a file not written to its end.
            guard let parsed = BlobHeader(header), !parsed.kind.isEmpty else {
                throw PBFError.truncated("a blob header")
            }
            guard parsed.size <= file.count - at else { throw PBFError.truncated("a blob") }
            let blob = UnsafeRawBufferPointer(rebasing: file[at..<(at + parsed.size)])
            at += parsed.size
            try body(header, parsed.kind, blob)
        }
        guard at == file.count else { throw PBFError.truncated("a blob length") }
    }

    static func data(in file: UnsafeRawBufferPointer) throws -> [UnsafeRawBufferPointer] {
        var blobs: [UnsafeRawBufferPointer] = []
        try forEach(in: file) { _, kind, blob in
            if kind == PBFSchema.dataBlob {
                blobs.append(blob)
            } else if kind == PBFSchema.headerBlob {
                try PBFHeader.refuseUnknownFeatures(in: blob)
            }
        }
        return blobs
    }

    /// Nil where the first blob is of another kind or cut short.
    static func header(in file: UnsafeRawBufferPointer) -> UnsafeRawBufferPointer? {
        guard PBFSchema.lengthPrefix <= file.count else { return nil }
        let start = PBFSchema.lengthPrefix + headerLength(in: file, at: 0)
        guard start <= file.count else { return nil }
        let bytes = UnsafeRawBufferPointer(rebasing: file[PBFSchema.lengthPrefix..<start])
        guard let header = BlobHeader(bytes), header.kind == PBFSchema.headerBlob, header.size <= file.count - start
        else { return nil }
        return UnsafeRawBufferPointer(rebasing: file[start..<(start + header.size)])
    }

    private static func headerLength(in file: UnsafeRawBufferPointer, at: Int) -> Int {
        Int(file.loadUnaligned(fromByteOffset: at, as: UInt32.self).bigEndian)
    }
}
