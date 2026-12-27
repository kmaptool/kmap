import Foundation

/// Rows of fine cells, and the ways that pass by them. So few points are in a band that a table of
/// them stays in the cache of a core.
struct RoadBand: Sendable {
    static let points = 1 << 14
    static let pairsPerCheck = 1 << 22

    let rows: ClosedRange<Int>
    let ways: [Int32]

    /// Bands with about as many points each.
    static func all(of network: RoadNetwork) -> [RoadBand] {
        let rows = wayRows(of: network)
        guard let least = rows.map(\.lowerBound).min(), let most = rows.map(\.upperBound).max() else { return [] }
        var weights = [Int](repeating: 0, count: most - least + 1)
        for (way, row) in rows.enumerated() { weights[row.lowerBound - least] += network.points(of: way).count }
        var bandOfRow = [Int32](repeating: 0, count: weights.count), starts: [Int] = [0], sum = 0
        for (row, weight) in weights.enumerated() {
            if sum >= points {
                starts.append(row)
                sum = 0
            }
            bandOfRow[row] = Int32(starts.count - 1)
            sum += weight
        }
        var ways = [[Int32]](repeating: [], count: starts.count)
        for (way, row) in rows.enumerated() {
            // A margin is less than a row.
            let first = max(0, row.lowerBound - least - 1)
            let last = min(weights.count - 1, row.upperBound - least + 1)
            for band in bandOfRow[first]...bandOfRow[last] { ways[Int(band)].append(Int32(way)) }
        }
        return starts.indices.map { band in
            let end = band + 1 < starts.count ? starts[band + 1] : weights.count
            return RoadBand(rows: least + starts[band]...least + end - 1, ways: ways[band])
        }
    }

    private static func wayRows(of network: RoadNetwork) -> [ClosedRange<Int>] {
        let ways = network.wayCount, perLane = RoadNetwork.waysPerLane, lanes = (ways + perLane - 1) / perLane
        let found = Locked([[ClosedRange<Int>]](repeating: [], count: lanes))
        DispatchQueue.concurrentPerform(iterations: lanes) { lane in
            let rows = (lane * perLane..<min(ways, (lane + 1) * perLane)).map { way in
                var least = Double.infinity, most = -Double.infinity
                for lat in network.lat[network.points(of: way)] {
                    least = min(least, lat)
                    most = max(most, lat)
                }
                return FineCells.row(least)...FineCells.row(most)
            }
            found.withLock { $0[lane] = rows }
        }
        return found.withLock { $0 }.flatMap { $0 }
    }
}
