import Foundation

/// Contours are added to the extract, as splitter cuts those of another file at the tiles.
struct ContourBlobs {
    /// In the order of their ids.
    let files: [URL]
    /// By file and blob.
    private var parts: [[OSMParts]]

    init(files: [URL]) {
        self.files = files
        parts = [[OSMParts]](repeating: [], count: files.count)
    }

    /// Returns the number of blobs.
    /// - Parameter check: called before each blob. Ends the copy where it throws.
    mutating func copy(_ part: OSMParts, into writer: PBFWriter, check: () throws -> Void = {}) throws -> Int {
        var count = 0
        var inflated = InflatedBlob()
        var buffers = DecodeBuffers()
        for (at, file) in files.enumerated() {
            var index = 0
            try Data(contentsOf: file, options: .alwaysMapped).withUnsafeBytes { bytes in
                try PBFBlobs.forEach(in: bytes) { header, kind, blob in
                    try check()
                    guard kind == PBFSchema.dataBlob else { return }
                    if index == parts[at].count {
                        try inflated.inflate(blob)
                        var sink = PartsOnly()
                        parts[at].append(
                            try inflated.withBytes { try BlockDecoder.decode($0, into: &sink, buffers: &buffers) }
                        )
                    }
                    defer { index += 1 }
                    guard parts[at][index].contains(part) else { return }
                    writer.copy(header: header, blob: blob)
                    count += 1
                }
            }
        }
        return count
    }
}
