import Foundation

/// Every slot is written by 1 thread, so there is no lock.
final class BlobPartsLog: @unchecked Sendable {
    private let url: URL
    private let lengths: [Int]
    /// Whether the header states the order.
    private let areSorted: Bool
    private let parts: UnsafeMutablePointer<OSMParts>

    init(url: URL, lengths: [Int], areSorted: Bool) {
        self.url = url
        self.lengths = lengths
        self.areSorted = areSorted
        parts = .allocate(capacity: lengths.count)
        parts.initialize(repeating: [], count: lengths.count)
    }

    deinit {
        parts.deinitialize(count: lengths.count).deallocate()
    }

    func note(_ blob: Int, holds held: OSMParts) {
        parts[blob] = held
    }

    /// After a whole pass only. A false order is refused here too: other passes may have skipped
    /// blobs by it.
    func keep() throws {
        let parts = Array(UnsafeBufferPointer(start: parts, count: lengths.count))
        guard !areSorted || SortedBlobs.areInOrder(parts) else { throw PBFError.unsorted }
        BlobParts.keep(KnownBlobs(lengths: lengths, parts: parts), of: url)
    }
}
