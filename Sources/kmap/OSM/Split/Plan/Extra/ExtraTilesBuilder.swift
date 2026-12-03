import Foundation

/// Gathers the nodes of `ExtraTiles`, repeats and all.
struct ExtraTilesBuilder {
    private var pairs: [NodeSet] = []
    /// Where each stretch that arrived sorted begins.
    private var sortedStarts: [Int] = []

    mutating func add(_ node: Int64, set: Int32) {
        assert(sortedStarts.isEmpty, "single nodes come before the sorted stretches")
        pairs.append(NodeSet(node: node, set: set))
    }

    mutating func add(sorted stretch: [NodeSet]) {
        sortedStarts.append(pairs.count)
        pairs.append(contentsOf: stretch)
    }

    /// Growing the array would hold it twice.
    mutating func reserve(_ count: Int) {
        pairs.reserveCapacity(pairs.count + count)
    }

    /// Joins the sets of a repeated node, and empties the builder.
    mutating func build(naming sets: inout TileSets) -> ExtraTiles {
        sort()
        var ids: [Int64] = [], numbers: [Int32] = []
        ids.reserveCapacity(pairs.count)
        numbers.reserveCapacity(pairs.count)
        for pair in pairs {
            if pair.node != ids.last {
                ids.append(pair.node)
                numbers.append(pair.set)
            } else if let held = numbers.last, held != pair.set {
                numbers[numbers.count - 1] = sets.intern(Set(sets[held]).union(sets[pair.set]))
            }
        }
        self = ExtraTilesBuilder()
        return ExtraTiles(ids: ids, sets: numbers)
    }

    private mutating func sort() {
        let unsorted = sortedStarts.first ?? pairs.count
        pairs[..<unsorted].sort { $0.node < $1.node }
        let bounds = [0] + sortedStarts + [pairs.count]
        StretchMerge.merge(&pairs, stretches: zip(bounds, bounds.dropFirst()).map { $0..<$1 })
    }
}
