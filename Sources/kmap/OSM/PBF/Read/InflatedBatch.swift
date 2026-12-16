import Foundation

struct InflatedBatch {
    private var blobs: [InflatedBlob]
    private var failures: [Error?]

    init(width: Int) {
        blobs = [InflatedBlob](repeating: InflatedBlob(), count: width)
        failures = [Error?](repeating: nil, count: width)
    }

    mutating func inflate(_ stored: ArraySlice<UnsafeRawBufferPointer>) throws {
        let stored = Array(stored)
        try blobs.withUnsafeMutableBufferPointer { blobs in
            try Lanes.each(stored.count, failures: &failures) { i in try blobs[i].inflate(stored[i]) }
        }
    }

    func decode<Sink: OSMSink>(_ i: Int, into sink: inout Sink, buffers: inout DecodeBuffers) throws -> OSMParts {
        try blobs[i].withBytes { try BlockDecoder.decode($0, into: &sink, buffers: &buffers) }
    }
}
