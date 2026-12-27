import Foundation

/// Finds the loose ends that stop short of another line. The ends are filed in a grid, not the
/// segments, which are 100 times as many, and every segment is taken past it.
struct LooseEndSearch {
    /// Weighted by seconds on Germany.
    private enum Step: Hashable, Sendable {
        case file, probe
    }

    private static let course = ProgressCourse<Step>([(.file, 5.2), (.probe, 1.7)])

    let network: RoadNetwork
    /// Metres.
    let limit: Double
    /// The roads past it are not all in the extract, and an end there may go on.
    var outline: RegionOutline?
    var progress = ProgressReport.silent

    /// The ends with the nearest road within `limit`, then with the others within the slip, as several
    /// may meet in 1 place, then so with the routes that are no roads, and every loose end.
    ///
    /// An end is in 1 band only, so no other writes it, and it meets the segments in the order of a
    /// single walk: of 2 lines as near, the first one stays.
    func candidates() -> (found: [RepairCandidate], loose: LooseEnds) {
        var loose = LooseEnds(of: network)
        let ends = loose.all()
        guard !ends.isEmpty else { return ([], loose) }
        let bands = LooseEndBands(ends, of: network, reach: limit)
        let probing = progress.part(.probe, of: Self.course)
        probing(0)
        let (roads, wayCount) = (network.roadCount, network.wayCount)
        let probe = LooseEndProbe(network: network, ends: ends), rows = wayRows()
        let found = [0..<roads, roads..<wayCount].flatMap { ways in
            lines(among: ways, by: probe, bands, rows, progress: probing).compactMap { end, line in
                line.distance <= limit ? RepairCandidate(end: ends[end], line: line) : nil
            }
        }
        let past = found.filter { candidate in
            let point = network.point(of: candidate.end)
            return outline?.contains(lat: network.lat[point], lon: network.lon[point]) == false
        }
        loose.forget(past.map(\.end))
        return (found.filter { loose.isLoose[LooseEnds.slot($0.end)] }, loose)
    }

    /// The nearest line of each end, then the others within the slip.
    private func lines(
        among ways: Range<Int>,
        by probe: LooseEndProbe,
        _ bands: LooseEndBands,
        _ wayRows: (low: [Int64], high: [Int64]),
        progress: ProgressReport
    ) -> [(end: Int, line: NearestLine)] {
        guard !ways.isEmpty else { return [] }
        var nearest = [NearestLine?](repeating: nil, count: probe.ends.count)
        let probed = Counter(), inSlip = Locked<[(end: Int, line: NearestLine)]>([])
        nearest.withUnsafeMutableBufferPointer { nearest in
            wayRows.low.withUnsafeBufferPointer { lowRow in
                wayRows.high.withUnsafeBufferPointer { highRow in
                    // A band writes its own ends only.
                    nonisolated(unsafe) let nearest = nearest, lowRow = lowRow, highRow = highRow
                    DispatchQueue.concurrentPerform(iterations: bands.count) { band in
                        let rows = bands.rows(of: band), grid = bands.tables[band]
                        var near: [(end: Int, line: NearestLine)] = []
                        for way in ways
                        where highRow[way] >= rows.lowerBound && lowRow[way] <= rows.upperBound {
                            let range = network.points(of: way)
                            for segment in range.lowerBound..<(range.upperBound - 1) {
                                probe.take(segment, of: way, grid: grid, nearest: nearest, inSlip: &near)
                            }
                        }
                        inSlip.withLock { $0 += near }
                        progress(Double(probed.incremented()) / Double(bands.count))
                    }
                }
            }
        }
        let others = others(than: nearest, among: inSlip.withLock { $0 })
        return nearest.enumerated().compactMap { end, line in line.map { (end, $0) } } + others
    }

    /// Each line once, where it is nearest to the end.
    private func others(
        than nearest: [NearestLine?],
        among lines: [(end: Int, line: NearestLine)]
    ) -> [(end: Int, line: NearestLine)] {
        let ordered = lines.sorted {
            ($0.end, $0.line.way, $0.line.distance, $0.line.segment)
                < ($1.end, $1.line.way, $1.line.distance, $1.line.segment)
        }
        return ordered.enumerated().filter { at, other in
            if at > 0, ordered[at - 1].end == other.end, ordered[at - 1].line.way == other.line.way { return false }
            return nearest[other.end]?.way != other.line.way
        }.map(\.element)
    }

    /// The lowest and the highest row of the points of each way.
    private func wayRows() -> (low: [Int64], high: [Int64]) {
        let ways = network.wayCount
        var low = [Int64](repeating: 0, count: ways)
        var high = [Int64](repeating: 0, count: ways)
        low.withUnsafeMutableBufferPointer { low in
            high.withUnsafeMutableBufferPointer { high in
                // Each lane has the slots of its own ways.
                nonisolated(unsafe) let low = low, high = high
                let perLane = RoadNetwork.waysPerLane
                DispatchQueue.concurrentPerform(iterations: (ways + perLane - 1) / perLane) { lane in
                    for way in lane * perLane..<min(ways, (lane + 1) * perLane) {
                        var least = Int64.max, most = Int64.min
                        for point in network.points(of: way) {
                            let row = RoadGrid.row(network.lat[point], RoadGrid.cellDegrees)
                            least = min(least, row)
                            most = max(most, row)
                        }
                        low[way] = least
                        high[way] = most
                    }
                }
            }
        }
        return (low, high)
    }
}
