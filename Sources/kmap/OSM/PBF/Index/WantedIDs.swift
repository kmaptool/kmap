import Foundation

/// Sorted ids, walked in step with a file.
struct WantedIDs {
    private let ids: [Int64]
    private var at = 0
    private var lastID = Int64.min

    init(_ wanted: Set<Int64>) {
        ids = wanted.sorted()
    }

    init(sorted: [Int64]) {
        ids = sorted
    }

    mutating func contains(_ id: Int64) -> Bool { rank(of: id) != nil }

    mutating func rank(of id: Int64) -> Int? {
        // A worker has started another run of blocks.
        if id < lastID { at = 0 }
        lastID = id
        if at < ids.count, ids[at] < id { at = gallop(to: id) }
        return at < ids.count && ids[at] == id ? at : nil
    }

    /// Doubling steps: the next wanted id is usually close.
    private func gallop(to id: Int64) -> Int {
        var low = at, step = 1, high = at + 1
        while high < ids.count, ids[high] < id {
            low = high
            step &*= 2
            high = low + step
        }
        return ids.withUnsafeBufferPointer {
            IDSearch.lowerBound(of: id, in: $0, within: low + 1..<min(high, ids.count))
        }
    }
}
