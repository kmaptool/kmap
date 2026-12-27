import Foundation

/// Used only on the queue of its stream.
final class BlobFile: @unchecked Sendable {
    /// Small, as a split has a file per tile.
    private static let flushThreshold = 1 << 20

    private let url: URL
    private let handle: FileHandle
    private let failed = Locked<Error?>(nil)
    /// Ahead of their turn.
    private var ready: [Int: PackedBlobs] = [:]
    private var appended = 0
    private var buffer = ProtoWriter(capacity: flushThreshold)

    init(_ url: URL) throws {
        self.url = url
        handle = try FileTools.openForWriting(url, appending: false)
    }

    /// After it nothing is written.
    var failure: Error? { failed.withLock { $0 } }

    /// Returns the number of batches whose turn it was.
    func take(_ packed: PackedBlobs, ticket: Int) -> Int {
        ready[ticket] = packed
        let first = appended
        while let next = ready.removeValue(forKey: appended) {
            next.write(to: &buffer)
            if buffer.count >= Self.flushThreshold { flush() }
            appended += 1
        }
        return appended - first
    }

    func close() throws { try FileTools.naming(url) { try handle.close() } }

    func flush() {
        guard !buffer.isEmpty else { return }
        defer { buffer.reset() }
        guard failure == nil else { return }
        do {
            try buffer.withUnsafeBytes { bytes in
                guard let start = bytes.baseAddress else { return }
                let data = Data(
                    bytesNoCopy: UnsafeMutableRawPointer(mutating: start),
                    count: bytes.count,
                    deallocator: .none
                )
                try FileTools.naming(url) { try handle.write(contentsOf: data) }
            }
        } catch {
            failed.withLock { $0 = error }
        }
    }
}
