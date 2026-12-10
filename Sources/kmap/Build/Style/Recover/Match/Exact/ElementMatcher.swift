import Foundation

/// Names the OSM way a map element was compiled from, or refuses.
enum ElementMatcher {
    static let minimumRun = 4
    static let tracedWhole = 0.9
    /// A candidate needs votes from 1 gram in this many before its runs are checked.
    static let checkedShare = 4
    /// A fill is assembled from many ways, so a ring is never asked for a longer run.
    static let ringRunCap = 32

    static func way<Chain: RandomAccessCollection>(
        of cells: Chain,
        in index: GroundIndex,
        ring: Bool = false
    ) -> Int32?
    where Chain.Element == UInt64, Chain.Index == Int {
        let n = cells.count
        let first = cells.startIndex
        let edge = n == GarminGrid.edgeVertices
        let grams =
            edge
            ? [CellGram.edge(cells[first], cells[first + 1])]
            : CellGram.grams(of: cells)
        guard !grams.isEmpty else { return nil }

        // Votes in both directions: mkgmap writes a way either way round.
        var votes: [Int32: Int] = [:]
        for gram in grams {
            for pair in index.slots(of: gram) {
                votes[pair.slot, default: 0] += 1
            }
        }
        let reversed =
            edge
            ? [CellGram.edge(cells[first + 1], cells[first])]
            : CellGram.gramsReversed(of: cells)
        for gram in reversed {
            for pair in index.slots(of: gram) {
                votes[pair.slot, default: 0] += 1
            }
        }
        // Not only the top voter: 2 overlapping ways split the vote.
        let wanted = threshold(n, ring: ring)
        let least = min(minimumRun, n)
        let floor = max(1, min(grams.count / checkedShare, minimumRun - 2))
        var standing: [WayCandidate] = []
        var pieces: [WayCandidate] = []
        for (slot, votes) in votes where votes >= floor {
            let way = index.ways[Int(slot)].cells
            let closed = way.count >= GarminGrid.ringVertices && way.first == way.last
            // A ring may start anywhere along a closed way.
            let along = ring && closed ? way + way.dropFirst() : way
            let aligned = alignment(of: cells, in: along, least: least).aligned
            guard aligned >= least else { continue }
            let candidate = WayCandidate(
                slot: slot,
                aligned: aligned,
                whole: ring && closed && Double(aligned) >= tracedWhole * Double(way.count)
            )
            if aligned >= wanted { standing.append(candidate) } else { pieces.append(candidate) }
        }
        if !standing.isEmpty { return settle(standing, length: n, in: index) }
        // A way split since is matched by its pieces together.
        guard pieces.count > 1,
            pieces.reduce(0, { $0 + $1.aligned }) >= wanted
        else { return nil }
        return settle(pieces, length: n, in: index)
    }

    /// A line must mostly be its way; a ring qualifies on a long run alone.
    static func threshold(_ elementLength: Int, ring: Bool = false) -> Int {
        let least = min(minimumRun, elementLength)
        return ring
            ? max(least, min(elementLength / 2, ringRunCap))
            : max(least, elementLength / 2)
    }

    /// The cells in runs of at least `least`, and the longest run, in the better direction.
    static func alignment<Chain: RandomAccessCollection>(
        of element: Chain,
        in way: [UInt64],
        least: Int = minimumRun
    ) -> (aligned: Int, longest: Int)
    where Chain.Element == UInt64, Chain.Index == Int {
        guard !element.isEmpty, !way.isEmpty else { return (0, 0) }
        var at: [UInt64: [Int32]] = [:]
        at.reserveCapacity(way.count)
        for (i, cell) in way.enumerated() { at[cell, default: []].append(Int32(i)) }
        let forward = runs(element, forward: true, at, way, least: least)
        let backward = runs(element, forward: false, at, way, least: least)
        return forward.aligned > backward.aligned
            || (forward.aligned == backward.aligned && forward.longest >= backward.longest)
            ? forward : backward
    }

    private static func settle(
        _ candidates: [WayCandidate],
        length: Int,
        in index: GroundIndex
    ) -> Int32? {
        if candidates.count == 1 { return candidates[0].slot }
        if let one = agreed(candidates, in: index) { return one }
        // A closed way traced whole is the element; the rest are neighbours sharing an edge.
        let itself = candidates.filter {
            $0.whole && Double($0.aligned) >= tracedWhole * Double(length)
        }
        if itself.count == 1 { return itself[0].slot }
        // The fill traces a hole's ring too.
        let outer = candidates.filter { !index.isInner($0.slot) }
        guard !outer.isEmpty else { return nil }
        if outer.count < candidates.count {
            if outer.count == 1 { return outer[0].slot }
            if let one = agreed(outer, in: index) { return one }
        }
        let whole = outer.filter { $0.whole && $0.aligned * 2 >= length }
        return whole.count == 1 ? whole[0].slot : nil
    }

    private static func agreed(_ candidates: [WayCandidate], in index: GroundIndex) -> Int32? {
        let meanings = Set(
            candidates.map {
                TagMeaning.of(index.tags(ofWay: $0.slot))
            }
        )
        guard meanings.count == 1 else { return nil }
        return candidates.max { ($0.aligned, $1.slot) < ($1.aligned, $0.slot) }?.slot
    }

    private static func runs<Chain: RandomAccessCollection>(
        _ element: Chain,
        forward: Bool,
        _ at: [UInt64: [Int32]],
        _ way: [UInt64],
        least: Int
    ) -> (aligned: Int, longest: Int)
    where Chain.Element == UInt64, Chain.Index == Int {
        let n = element.count
        let base = element.startIndex
        func cell(_ i: Int) -> UInt64 { element[base + (forward ? i : n - 1 - i)] }
        var aligned = 0
        var best = 0
        var i = 0
        while i < n {
            // Nodes closer than the grid share a cell, so every place is tried.
            var longestHere = 0
            for start in at[cell(i)] ?? [] {
                var runLength = 1
                while i + runLength < n, Int(start) + runLength < way.count,
                    cell(i + runLength) == way[Int(start) + runLength]
                {
                    runLength += 1
                }
                if runLength > longestHere { longestHere = runLength }
            }
            if longestHere > best { best = longestHere }
            if longestHere >= least { aligned += longestHere }
            i += max(1, longestHere)
        }
        return (aligned, best)
    }
}
