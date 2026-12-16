import Foundation

/// Ranges of ids with about the same number of nodes, from a sample.
struct IDRanges {
    /// Per range.
    private static let samples = 64

    /// The first ids of the ranges, without the first range.
    private let starts: [Int64]

    init(_ count: Int, over claims: [[NodeClaim]], nodes: Int) {
        let step = max(1, nodes / (count * Self.samples))
        var sampled: [Int64] = []
        var next = 0
        for claim in claims.joined() {
            while next < claim.nodes.count {
                sampled.append(claim.nodes[next])
                next += step
            }
            next -= claim.nodes.count
        }
        sampled.sort()
        starts = sampled.isEmpty ? [] : (1..<count).map { sampled[$0 * sampled.count / count] }
    }

    var count: Int { starts.count + 1 }

    /// `near` is the range of the node before, mostly that of `id` too.
    @inline(__always)
    func range(of id: Int64, near: Int) -> Int {
        starts.withUnsafeBufferPointer { starts in
            if near == 0 || starts[near - 1] <= id, near == starts.count || id < starts[near] { return near }
            var low = 0, high = starts.count
            while low < high {
                let middle = (low + high) / 2
                if starts[middle] <= id { low = middle + 1 } else { high = middle }
            }
            return low
        }
    }
}
