import Foundation

/// Merges sorted stretches of an array, 2 and 2, on every core.
enum StretchMerge {
    static func merge(_ pairs: inout [NodeSet], stretches: [Range<Int>]) {
        var stretches = stretches.filter { !$0.isEmpty }
        guard stretches.count > 1 else { return }
        var target = [NodeSet](repeating: NodeSet(node: 0, set: 0), count: pairs.count)
        while stretches.count > 1 {
            let round = stretches
            stretches = pairs.withUnsafeBufferPointer { from in
                target.withUnsafeMutableBufferPointer { into in mergeRound(round, from: from, into: into) }
            }
            swap(&pairs, &target)
        }
    }

    /// Returns the stretches left.
    private static func mergeRound(
        _ stretches: [Range<Int>],
        from: UnsafeBufferPointer<NodeSet>,
        into: UnsafeMutableBufferPointer<NodeSet>
    ) -> [Range<Int>] {
        // Each merge has its own stretches.
        nonisolated(unsafe) let from = from, into = into
        let merged = (stretches.count + 1) / 2
        DispatchQueue.concurrentPerform(iterations: merged) { at in
            let left = stretches[2 * at]
            let right = 2 * at + 1 < stretches.count ? stretches[2 * at + 1] : left.upperBound..<left.upperBound
            merge(left, right, from: from, into: into)
        }
        return (0..<merged).map {
            stretches[2 * $0].lowerBound..<stretches[min(2 * $0 + 1, stretches.count - 1)].upperBound
        }
    }

    private static func merge(
        _ left: Range<Int>,
        _ right: Range<Int>,
        from: UnsafeBufferPointer<NodeSet>,
        into: UnsafeMutableBufferPointer<NodeSet>
    ) {
        var l = left.lowerBound, r = right.lowerBound, out = left.lowerBound
        while l < left.upperBound, r < right.upperBound {
            if from[r].node < from[l].node {
                into[out] = from[r]
                r += 1
            } else {
                into[out] = from[l]
                l += 1
            }
            out += 1
        }
        while l < left.upperBound { into[out] = from[l]; l += 1; out += 1 }
        while r < right.upperBound { into[out] = from[r]; r += 1; out += 1 }
    }
}
