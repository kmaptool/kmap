import Foundation

/// Decodes blocks in any order, each into the sink that is free.
struct BlockLanes {
    let blobs: [UnsafeRawBufferPointer]
    let notes: BlobNotes?
    let shouldStop: () -> Bool
    let progress: ProgressReport

    private let claimed = Locked(0)
    private let hasFailed = Locked(false)

    func decode<Sink: OSMSink>(into sinks: inout [Sink]) throws {
        var failures = [Error?](repeating: nil, count: sinks.count)
        try sinks.withUnsafeMutableBufferPointer { sinks in
            try Lanes.each(sinks.count, failures: &failures) { lane in
                do {
                    try fill(&sinks[lane])
                } catch {
                    hasFailed.withLock { $0 = true }
                    throw error
                }
            }
        }
    }

    private func fill<Sink: OSMSink>(_ sink: inout Sink) throws {
        var inflated = InflatedBlob()
        var buffers = DecodeBuffers()
        while case let index = claimed.takeNext(), index < blobs.count, !hasFailed.withLock({ $0 }) {
            if shouldStop() { throw CancellationError() }
            try inflated.inflate(blobs[index])
            let held = try inflated.withBytes { try BlockDecoder.decode($0, into: &sink, buffers: &buffers) }
            try notes?.note(index, holds: held)
            progress(Double(index + 1) / Double(blobs.count))
        }
    }
}
