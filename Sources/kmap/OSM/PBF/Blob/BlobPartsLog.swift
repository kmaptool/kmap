import Foundation

/// Every slot is written by 1 thread, so there is no lock.
final class BlobPartsLog: @unchecked Sendable {
    private let url: URL
    private let lengths: [Int]
    private let parts: UnsafeMutablePointer<OSMParts>

    init(url: URL, lengths: [Int]) {
        self.url = url
        self.lengths = lengths
        parts = .allocate(capacity: lengths.count)
        parts.initialize(repeating: [], count: lengths.count)
    }

    deinit {
        parts.deinitialize(count: lengths.count).deallocate()
    }

    func note(_ blob: Int, holds held: OSMParts) {
        parts[blob] = held
    }

    /// After a whole pass only.
    func keep() {
        let parts = Array(UnsafeBufferPointer(start: parts, count: lengths.count))
        BlobParts.keep(KnownBlobs(lengths: lengths, parts: parts), of: url)
    }
}
