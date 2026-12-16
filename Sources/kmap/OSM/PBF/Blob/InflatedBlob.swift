import Foundation

/// The contents of a blob, in memory used again for the next.
struct InflatedBlob {
    private var memory: [UInt8] = []
    private var size = 0

    init() {}

    init(_ blob: UnsafeRawBufferPointer) throws {
        try inflate(blob)
    }

    mutating func inflate(_ blob: UnsafeRawBufferPointer) throws {
        size = try BlobPayload(blob).inflate(into: &memory)
    }

    func withBytes<Result>(_ body: (UnsafeRawBufferPointer) throws -> Result) rethrows -> Result {
        try memory.withUnsafeBytes { try body(UnsafeRawBufferPointer(rebasing: $0[0..<size])) }
    }
}
