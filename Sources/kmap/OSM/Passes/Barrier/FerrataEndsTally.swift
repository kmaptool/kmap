import Foundation

/// The ends of the via ferrata routes of an extract: the nodes that end 1 via ferrata and are in no
/// other. The joint of 2 pieces is none, nor is the node where a branch joins.
struct FerrataEndsTally {
    /// The nodes of each via ferrata.
    private var ways: [Int64: [Int64]] = [:]

    /// - Parameter merges: from a node to the one in its place.
    func routeEnds(after merges: [Int64: Int64]) -> Set<Int64> {
        var counts: [Int64: Int] = [:], inner: Set<Int64> = []
        for refs in ways.values {
            let refs = refs.map { merges[$0] ?? $0 }
            guard let first = refs.first, let last = refs.last else { continue }
            counts[first, default: 0] += 1
            counts[last, default: 0] += 1
            inner.formUnion(refs.dropFirst().dropLast())
        }
        return Set(counts.compactMap { $0.value == 1 && !inner.contains($0.key) ? $0.key : nil })
    }

    mutating func note(way: Int64, highway: String?, refs: ArraySlice<Int64>) {
        if highway == "via_ferrata" { ways[way] = Array(refs) }
    }

    /// Takes in the ways of a later block. Of a repeated way the last copy counts, as in a map.
    mutating func add(_ block: FerrataEndsTally) { ways.merge(block.ways) { _, last in last } }

    /// Takes in the ways of another extract, which may have some of the same.
    mutating func join(_ other: FerrataEndsTally) { ways.merge(other.ways) { first, _ in first } }

    mutating func clear() { ways.removeAll(keepingCapacity: true) }
}
