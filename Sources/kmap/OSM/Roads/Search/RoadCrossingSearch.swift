import Foundation

/// Finds where the lines of 2 plain roads pass through each other. The segments of a
/// band are filed by cell, and those of a cell are compared.
struct RoadCrossingSearch {
    /// The segments of a band. Those of cell `i` are `starts[i]..<starts[i + 1]` of `order`. Cells may
    /// share a number.
    private struct Cells {
        var segments: [(way: Int32, segment: Int32)] = []
        /// The least latitude and longitude, and the most negated: 1 comparison is enough then.
        var boxes: [SIMD4<Double>] = []
        var starts: [Int32] = []
        var order: [Int32] = []

        /// The pairs of 2 ways with boxes that meet, once or more. Counted by hand: a range is
        /// slower here.
        @inline(__always)
        func eachNearPair(
            until shouldStop: () -> Bool,
            _ body: ((way: Int32, segment: Int32), (way: Int32, segment: Int32)) -> Void
        ) {
            segments.withUnsafeBufferPointer { segments in
                boxes.withUnsafeBufferPointer { boxes in
                    starts.withUnsafeBufferPointer { starts in
                        order.withUnsafeBufferPointer { order in
                            var cell = 0, pairs = 0
                            while cell + 1 < starts.count {
                                var a = Int(starts[cell])
                                let end = Int(starts[cell + 1])
                                pairs += (end - a) * (end - a)
                                if pairs > RoadBand.pairsPerCheck {
                                    if shouldStop() { return }
                                    pairs = 0
                                }
                                while a < end {
                                    let one = Int(order[a]), box = boxes[one]
                                    let reach = SIMD4(-box.z, -box.w, -box.x, -box.y)
                                    var b = a + 1
                                    while b < end {
                                        let two = Int(order[b])
                                        if all(boxes[two] .<= reach), segments[one].way != segments[two].way {
                                            body(segments[one], segments[two])
                                        }
                                        b += 1
                                    }
                                    a += 1
                                }
                                cell += 1
                            }
                        }
                    }
                }
            }
        }
    }

    let network: RoadNetwork
    let bands: [RoadBand]
    var shouldStop: @Sendable () -> Bool = { false }

    /// In the order of the segments.
    func crossings() -> [RoadCrossing] {
        let found = Locked([[RoadCrossing]](repeating: [], count: bands.count))
        DispatchQueue.concurrentPerform(iterations: bands.count) { band in
            let crossings = crossings(in: bands[band])
            found.withLock { $0[band] = crossings }
        }
        return Self.once(found.withLock { $0 }.flatMap { $0 })
    }

    /// In order. 2 segments may be in several cells together.
    private static func once(_ found: [RoadCrossing]) -> [RoadCrossing] {
        found.sorted { ($0.first.segment, $0.other.segment) < ($1.first.segment, $1.other.segment) }
            .reduce(into: []) { kept, crossing in
                if let last = kept.last, last.first == crossing.first, last.other == crossing.other { return }
                kept.append(crossing)
            }
    }

    private func crossings(in band: RoadBand) -> [RoadCrossing] {
        let cells = cells(of: band)
        var found: [RoadCrossing] = [], most = RoadBand.points
        cells.eachNearPair(until: shouldStop) { one, two in
            guard let crossing = crossing(of: one, two) else { return }
            found.append(crossing)
            guard found.count > most else { return }
            // Long lines share many cells.
            found = Self.once(found)
            most = max(most, 2 * found.count)
        }
        return found
    }

    private func cells(of band: RoadBand) -> Cells {
        var cells = Cells(), filed: [(cell: Int32, segment: Int32)] = []
        // A long segment comes by the same number again.
        var last = [Int32](repeating: -1, count: RoadBand.points)
        cells.segments.reserveCapacity(RoadBand.points * 2)
        cells.boxes.reserveCapacity(RoadBand.points * 2)
        filed.reserveCapacity(RoadBand.points * 2)
        let plain = band.ways.filter { network.isPlain[Int($0)] }
        network.lat.withUnsafeBufferPointer { lat in
            network.lon.withUnsafeBufferPointer { lon in
                for way in plain {
                    let points = network.points(of: Int(way))
                    for a in points.lowerBound..<(points.upperBound - 1) {
                        let segment = GroundSegment(
                            from: SIMD2(lat[a], lon[a]),
                            to: SIMD2(lat[a + 1], lon[a + 1]),
                            margin: .zero
                        )
                        let number = Int32(cells.segments.count), known = filed.count
                        FineCells.each(of: segment, in: band.rows) { row, column in
                            let cell = FineCells.home(row, column) & (RoadBand.points - 1)
                            guard last[cell] != number else { return }
                            last[cell] = number
                            filed.append((Int32(cell), number))
                        }
                        guard filed.count > known else { continue }
                        cells.segments.append((way, Int32(a)))
                        cells.boxes.append(SIMD4(segment.south, segment.west, -segment.north, -segment.east))
                    }
                }
            }
        }
        cells.starts = [Int32](repeating: 0, count: RoadBand.points + 1)
        for (cell, _) in filed { cells.starts[Int(cell) + 1] += 1 }
        for cell in 0..<RoadBand.points { cells.starts[cell + 1] += cells.starts[cell] }
        var next = cells.starts
        cells.order = [Int32](repeating: 0, count: filed.count)
        for (cell, segment) in filed {
            cells.order[Int(next[Int(cell)])] = segment
            next[Int(cell)] += 1
        }
        return cells
    }

    private func crossing(of one: (way: Int32, segment: Int32), _ two: (way: Int32, segment: Int32)) -> RoadCrossing? {
        let (first, other) = one.way < two.way ? (one, two) : (two, one)
        let a = Int(first.segment), c = Int(other.segment), refs = network.refs
        // Most pairs are of roads that meet in a node.
        guard refs[a] != refs[c], refs[a] != refs[c + 1], refs[a + 1] != refs[c], refs[a + 1] != refs[c + 1],
            let place = SegmentCrossing.place(self.place(a), self.place(a + 1), self.place(c), self.place(c + 1))
        else { return nil }
        return RoadCrossing(first: (first.way, first.segment), other: (other.way, other.segment), place: place)
    }

    @inline(__always)
    private func place(_ point: Int) -> (lat: Double, lon: Double) { (network.lat[point], network.lon[point]) }
}
