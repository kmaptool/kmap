import Foundation

/// Finds the places of the points of ways, and drops the points without one and the runs too short
/// without them.
struct RunCompaction {
    /// Runs taken together. `slots` start at the first point of the first run. `targets` are the
    /// starts of the runs in the output, or -1 for a run dropped.
    private struct Stretch {
        let range: Range<Int>
        let slots: [Int64]
        let targets: [Int]
    }

    /// Limits the memory for the slots.
    private static let pointsPerStretch = 1 << 22
    private static let runsPerLane = 1 << 12

    let refs: [Int64]
    /// Run `i` has the points `runs[i]..<runs[i + 1]`.
    let runs: [Int32]
    let places: NodePlaces
    let cut: LongitudeCut

    /// Calls `kept` in order with each run kept and the end of its points. Returns the number of
    /// points kept.
    func write(to out: KeptPoints, progress: ProgressReport, kept: (Int, Int) -> Void) -> Int {
        var slots = [Int64](repeating: -1, count: min(refs.count, Self.pointsPerStretch))
        var total = 0
        var run = 0
        while run < runs.count - 1 {
            let range = run..<stretchEnd(from: run)
            let points = Int(runs[range.lowerBound])..<Int(runs[range.upperBound])
            if points.count > slots.count { slots = [Int64](repeating: -1, count: points.count) }
            lookUp(points, into: &slots)
            var targets = countKept(range, slots: slots)
            for one in targets.indices {
                targets[one] = Self.place(targets[one], total: &total)
                if targets[one] >= 0 { kept(range.lowerBound + one, total) }
            }
            copy(Stretch(range: range, slots: slots, targets: targets), into: out)
            run = range.upperBound
            progress(Double(run) / Double(max(1, runs.count - 1)))
        }
        return total
    }

    /// The start of a run in the output, or -1 for one too short. `total` moves past it.
    private static func place(_ points: Int, total: inout Int) -> Int {
        guard points >= RoadNetwork.leastPoints else { return -1 }
        defer { total += points }
        return total
    }

    /// `slots` start at the point `base`.
    @inline(__always)
    private static func slots(
        of run: Int,
        runs: UnsafeBufferPointer<Int32>,
        in slots: UnsafeBufferPointer<Int64>,
        from base: Int
    ) -> UnsafeBufferPointer<Int64> {
        UnsafeBufferPointer(rebasing: slots[Int(runs[run]) - base..<Int(runs[run + 1]) - base])
    }

    /// A longitude less than half a turn from the point before it.
    @inline(__always)
    private static func near(_ last: Double, _ lon: Double) -> Double {
        lon - last > 180 ? lon - 360 : lon - last < -180 ? lon + 360 : lon
    }

    private static func acrossLanes(_ count: Int, _ body: @Sendable (Int) -> Void) {
        DispatchQueue.concurrentPerform(iterations: (count + runsPerLane - 1) / runsPerLane) { lane in
            for one in lane * runsPerLane..<min(count, (lane + 1) * runsPerLane) { body(one) }
        }
    }

    /// As many whole runs as fit, and at least 1.
    private func stretchEnd(from run: Int) -> Int {
        let count = runs.count - 1
        let from = Int(runs[run])
        var last = run + 1
        while last < count, Int(runs[last + 1]) - from <= Self.pointsPerStretch { last += 1 }
        return last
    }

    private func lookUp(_ points: Range<Int>, into slots: inout [Int64]) {
        refs.withUnsafeBufferPointer { all in
            slots.withUnsafeMutableBufferPointer { out in
                guard let into = out.baseAddress, !points.isEmpty else { return }
                places.slots(of: UnsafeBufferPointer(rebasing: all[points]), into: into)
            }
        }
    }

    private func countKept(_ range: Range<Int>, slots: [Int64]) -> [Int] {
        var counts = [Int](repeating: 0, count: range.count)
        let base = Int(runs[range.lowerBound])
        runs.withUnsafeBufferPointer { runs in
            slots.withUnsafeBufferPointer { slots in
                counts.withUnsafeMutableBufferPointer { counts in
                    // Each lane counts its own runs.
                    nonisolated(unsafe) let runs = runs, slots = slots, counts = counts
                    Self.acrossLanes(range.count) { one in
                        let points = Self.slots(of: range.lowerBound + one, runs: runs, in: slots, from: base)
                        counts[one] = points.reduce(0) { $1 >= 0 ? $0 + 1 : $0 }
                    }
                }
            }
        }
        return counts
    }

    private func copy(_ stretch: Stretch, into out: KeptPoints) {
        let first = stretch.range.lowerBound, targets = stretch.targets
        let base = Int(runs[first]), cut = cut
        refs.withUnsafeBufferPointer { refs in
            places.lat.withUnsafeBufferPointer { lat in
                places.lon.withUnsafeBufferPointer { lon in
                    runs.withUnsafeBufferPointer { runs in
                        stretch.slots.withUnsafeBufferPointer { slots in
                            // Each lane copies its own runs; the tables are only read.
                            nonisolated(unsafe) let refs = refs, lat = lat, lon = lon, runs = runs, slots = slots
                            Self.acrossLanes(stretch.range.count) { one in
                                guard targets[one] >= 0 else { return }
                                let run = first + one
                                let points = Self.slots(of: run, runs: runs, in: slots, from: base)
                                var at = targets[one]
                                for i in 0..<points.count where points[i] >= 0 {
                                    let slot = Int(points[i])
                                    out.lat[at] = lat[slot]
                                    let place = cut.placed(lon[slot])
                                    out.lon[at] = at == targets[one] ? place : Self.near(out.lon[at - 1], place)
                                    out.refs?[at] = refs[Int(runs[run]) + i]
                                    at += 1
                                }
                            }
                        }
                    }
                }
            }
        }
    }
}
