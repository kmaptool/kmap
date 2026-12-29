import Foundation

/// Spreads the tiles of ways onto their nodes. Each range of ids is sorted separately, so that the
/// pairs of a node and a set, gigabytes of them, are in memory once.
struct NodeSpread {
    private enum Step { case gather, settle, join }

    /// The place of a node, and another set of its tiles.
    private typealias Join = (at: Int, set: Int32)

    /// Weighted by seconds on 3 regions with contours.
    private static let course = ProgressCourse<Step>([(.gather, 0.3), (.settle, 0.5), (.join, 0.1)])
    /// A worker copies 1 range at a time.
    private static let rangesPerWorker = 8

    private let claims: [[NodeClaim]]
    private let ranges: IDRanges
    /// The first place for the nodes of each part of `claims`, by range.
    private let places: [[Int]]
    private let bounds: [Range<Int>]

    private init(_ claims: [[NodeClaim]]) {
        self.claims = claims
        let nodes = claims.joined().reduce(0) { $0 + $1.nodes.count }
        let ranges = IDRanges(Workers.besideIO * Self.rangesPerWorker, over: claims, nodes: nodes)
        self.ranges = ranges
        var places = Lanes.map(claims.count, lanes: Workers.besideIO) { part in
            var counts = [Int](repeating: 0, count: ranges.count)
            var range = 0
            for claim in claims[part] {
                for node in claim.nodes {
                    range = ranges.range(of: node, near: range)
                    counts[range] += 1
                }
            }
            return counts
        }
        var bounds: [Range<Int>] = []
        var at = 0
        for range in 0..<ranges.count {
            let start = at
            for part in places.indices {
                let count = places[part][range]
                places[part][range] = at
                at += count
            }
            bounds.append(start..<at)
        }
        self.places = places
        self.bounds = bounds
    }

    private var count: Int { bounds.last?.upperBound ?? 0 }

    /// `members` have tiles of their own, not by a way.
    static func spread(
        _ wayTiles: [Int64: Int32],
        refs: [Int64: [Int64]],
        members: [NodeClaim],
        naming sets: inout TileSets,
        report: ProgressReport = .silent
    ) -> ExtraTiles {
        let spread = NodeSpread(claims(of: wayTiles, refs: refs) + [members])
        let built = spread.build(naming: &sets, report: report)
        report(1)
        return built
    }

    private static func claims(of wayTiles: [Int64: Int32], refs: [Int64: [Int64]]) -> [[NodeClaim]] {
        let ways = Array(wayTiles)
        let parts = Workers.besideIO * rangesPerWorker
        return Lanes.map(parts, lanes: Workers.besideIO) { part in
            ways[part * ways.count / parts..<(part + 1) * ways.count / parts].compactMap { way, set in
                refs[way].map { NodeClaim(nodes: $0, set: set) }
            }
        }
    }

    private func build(naming sets: inout TileSets, report: ProgressReport) -> ExtraTiles {
        let ids = UnsafeMutableBufferPointer<Int64>.allocate(capacity: count)
        defer { ids.deallocate() }
        let packed = PackedIDs(expecting: count)
        let numbers = [Int32](unsafeUninitializedCapacity: count) { numbers, filled in
            lay(into: ids, numbers)
            report(Self.course.position(.settle))
            let settled = settle(ids, numbers)
            report(Self.course.position(.join))
            for (at, set) in settled.lazy.flatMap(\.joins) {
                numbers[at] = sets.intern(Set(sets[numbers[at]]).union(sets[set]))
            }
            // Without the gaps between the ranges.
            for (range, kept) in zip(bounds, settled.map(\.kept)) where kept > 0 {
                packed.append(UnsafeBufferPointer(rebasing: ids[range.lowerBound..<range.lowerBound + kept]))
                (numbers.baseAddress! + filled).update(from: numbers.baseAddress! + range.lowerBound, count: kept)
                filled += kept
            }
        }
        return ExtraTiles(ids: IDIndex(packed), sets: numbers)
    }

    private func lay(into ids: UnsafeMutableBufferPointer<Int64>, _ numbers: UnsafeMutableBufferPointer<Int32>) {
        // Each part has its own places.
        nonisolated(unsafe) let ids = ids, numbers = numbers
        _ = Lanes.map(claims.count, lanes: Workers.besideIO) { part in
            var places = places[part]
            var range = 0
            for claim in claims[part] {
                for node in claim.nodes {
                    range = ranges.range(of: node, near: range)
                    ids[places[range]] = node
                    numbers[places[range]] = claim.set
                    places[range] += 1
                }
            }
        }
    }

    private func settle(
        _ ids: UnsafeMutableBufferPointer<Int64>,
        _ numbers: UnsafeMutableBufferPointer<Int32>
    ) -> [(kept: Int, joins: [Join])] {
        // The ranges do not overlap.
        nonisolated(unsafe) let ids = ids, numbers = numbers
        return Lanes.map(bounds.count, lanes: Workers.besideIO) { Self.settle(bounds[$0], of: ids, numbers) }
    }

    /// Sorts 1 range and keeps each node once, at the start of the range.
    private static func settle(
        _ range: Range<Int>,
        of ids: UnsafeMutableBufferPointer<Int64>,
        _ numbers: UnsafeMutableBufferPointer<Int32>
    ) -> (kept: Int, joins: [Join]) {
        var pairs = range.map { (node: ids[$0], set: numbers[$0]) }
        pairs.sort { $0.node != $1.node ? $0.node < $1.node : $0.set < $1.set }
        var joins: [Join] = []
        var next = range.lowerBound
        var last = Int32.min
        for (node, set) in pairs {
            if next > range.lowerBound, ids[next - 1] == node {
                if set != last { joins.append((next - 1, set)) }
            } else {
                ids[next] = node
                numbers[next] = set
                next += 1
            }
            last = set
        }
        return (next - range.lowerBound, joins)
    }
}
