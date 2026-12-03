import Foundation

/// The set of tiles of each node that must reach tiles beyond its own.
struct ExtraTiles {
    /// Steps taken before searching instead.
    private static let walk = 64

    private let ids: [Int64]
    private let sets: [Int32]

    init(ids: [Int64] = [], sets: [Int32] = []) {
        self.ids = ids
        self.sets = sets
    }

    var isEmpty: Bool { ids.isEmpty }

    /// `at` is the caller's cursor, quick for ascending queries.
    func set(of id: Int64, walking at: inout Int) -> Int? {
        ids.withUnsafeBufferPointer { ids -> Int? in
            // Most nodes have none.
            if at == 0 || ids[at - 1] < id, at == ids.count || ids[at] > id { return nil }
            let limit = min(ids.count, at + Self.walk)
            var next = at
            if next < limit, ids[next] <= id {
                while next < limit, ids[next] < id { next += 1 }
            } else {
                next = limit
            }
            at = next < limit ? next : IDSearch.lowerBound(of: id, in: ids, within: 0..<ids.count)
            return at < ids.count && ids[at] == id ? Int(sets[at]) : nil
        }
    }
}
