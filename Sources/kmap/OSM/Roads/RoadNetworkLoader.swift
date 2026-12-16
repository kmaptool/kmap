import Foundation

/// Reads a `RoadNetwork` in 2 passes: nodes come before ways in a PBF, so the wanted ones are not
/// known at first.
struct RoadNetworkLoader {
    enum Trouble: Error, CustomStringConvertible, LocalizedError {
        case tooLarge

        var description: String {
            "the extract holds more road and obstacle points than the repair can number"
                + " -- build it without --repair-ends, or in parts"
        }
        var errorDescription: String? { description }
    }

    let url: URL
    /// True ends the load. The cancellation of a task is not seen on other threads.
    var shouldStop: () -> Bool = { false }
    var progress = ProgressReport.silent
    var inventedIDs = InventedIDs.slice(ofRegion: 0)

    /// Weighted by seconds on Germany.
    private enum Step: Hashable, Sendable {
        case shapes, nodes, place
    }

    private enum Placed: Hashable, Sendable {
        case roads, obstacles
    }

    private static let course = ProgressCourse<Step>([(.shapes, 15.2), (.nodes, 4.6), (.place, 10.4)])

    /// Ways of different levels do not meet.
    static func level(layer: String, bridge: String, tunnel: String) -> Int32 {
        // Clamped, as `layer` is free text and might overflow.
        let deck = min(max(Int32(layer) ?? 0, -furthestLayer), furthestLayer)
        // A passage through a building is at street level.
        let underground = tunnel != "no" && tunnel != "building_passage"
        return deck * levelsPerDeck + (bridge == "no" ? 0 : bridgeLevel) + (underground ? tunnelLevel : 0)
    }

    private static let furthestLayer: Int32 = 1000
    /// The 2 low bits of a level are the flags of a bridge and a tunnel.
    private static let levelsPerDeck: Int32 = 4
    private static let bridgeLevel: Int32 = 2
    private static let tunnelLevel: Int32 = 1

    private static let cliffKinds: Set<String> = ["cliff", "arete"]
    private static let ravineKinds: Set<String> = ["gully", "gorge", "sinkhole"]
    private static let waterKinds: Set<String> = ["river", "canal"]
    private static let embankmentKinds: Set<String> = ["embankment", "pier", "breakwater"]

    static func obstacleKind(
        barrier: String?,
        natural: String?,
        waterway: String?,
        manMade: String?,
        building: Bool
    ) -> ObstacleKind? {
        if let barrier, OSMCensus.enclosing.contains(barrier) { return .fence }
        if barrier != nil { return .barrier }
        if let natural, cliffKinds.contains(natural) { return .cliff }
        if building { return .building }
        if let natural, ravineKinds.contains(natural) { return .ravine }
        if let waterway, waterKinds.contains(waterway) { return .water }
        if let manMade, embankmentKinds.contains(manMade) { return .embankment }
        return nil
    }

    func load() throws -> RoadNetwork {
        let course = Self.course
        let shape = try collectShapes(progress: progress.part(.shapes, of: course))
        let unique = IDSort.unique(of: [shape.network.refs, shape.obstacleRefs])
        let reader = PBFReader(url: url, shouldStop: shouldStop, progress: progress.part(.nodes, of: course))
        let (places, noExit, gates, free) = try NodePlacesReader(reader: reader)
            .placesAndEnds(of: unique, slice: inventedIDs)
        defer { progress(1) }

        // The cut of an extract runs through ways. Points without a node are dropped, and so are
        // the ways too short without them.
        var network = RoadNetwork()
        network.vocabulary = shape.network.vocabulary
        network.noExit = noExit
        network.gates = gates
        network.freeID = free
        network.passages = shape.network.passages
        let placing = ProgressCourse<Placed>([
            (.roads, Double(shape.network.refs.count)), (.obstacles, Double(shape.obstacleRefs.count))
        ])
        let place = progress.part(.place, of: course)
        Self.placeWays(of: shape, at: places, into: &network, progress: place.part(.roads, of: placing))
        Self.placeObstacles(of: shape, at: places, into: &network, progress: place.part(.obstacles, of: placing))
        return network
    }

    private func collectShapes(progress: ProgressReport) throws -> ShapeCollector {
        var shape = ShapeCollector()
        var vocabulary: [String: UInt8] = [:]
        var reader = PBFReader(url: url, shouldStop: shouldStop)
        reader.progress = progress
        try reader.readInOrder(make: { ShapeCollector() }) { part in
            try shape.absorb(part, vocabulary: &vocabulary)
            part.clear()
        }
        return shape
    }

    private static func placeWays(
        of shape: ShapeCollector,
        at places: NodePlaces,
        into network: inout RoadNetwork,
        progress: ProgressReport
    ) {
        network.wayID.reserveCapacity(shape.network.wayCount)
        // For all the points, cut to those kept at the end.
        let count = shape.network.refs.count
        var refs = [Int64](repeating: 0, count: count)
        var lat = [Double](repeating: 0, count: count)
        var lon = [Double](repeating: 0, count: count)
        let points = refs.withUnsafeMutableBufferPointer { refs in
            lat.withUnsafeMutableBufferPointer { lat in
                lon.withUnsafeMutableBufferPointer { lon in
                    let into = Kept(lat: lat, lon: lon, refs: refs)
                    return compact(
                        shape.network.refs,
                        runs: shape.network.start,
                        in: places,
                        into: into,
                        progress: progress
                    ) {
                        way,
                        end in
                        network.wayID.append(shape.network.wayID[way])
                        network.level.append(shape.network.level[way])
                        network.start.append(Int32(end))
                    }
                }
            }
        }
        refs.removeLast(count - points)
        lat.removeLast(count - points)
        lon.removeLast(count - points)
        network.refs = refs
        network.lat = lat
        network.lon = lon
    }

    private static func placeObstacles(
        of shape: ShapeCollector,
        at places: NodePlaces,
        into network: inout RoadNetwork,
        progress: ProgressReport
    ) {
        let count = shape.obstacleRefs.count
        var lat = [Double](repeating: 0, count: count)
        var lon = [Double](repeating: 0, count: count)
        let points = lat.withUnsafeMutableBufferPointer { lat in
            lon.withUnsafeMutableBufferPointer { lon in
                let into = Kept(lat: lat, lon: lon, refs: nil)
                return compact(
                    shape.obstacleRefs,
                    runs: shape.network.obstacleStart,
                    in: places,
                    into: into,
                    progress: progress
                ) {
                    obstacle,
                    end in
                    network.obstacleKind.append(shape.network.obstacleKind[obstacle])
                    network.obstacleWord.append(shape.network.obstacleWord[obstacle])
                    network.obstacleHeight.append(shape.network.obstacleHeight[obstacle])
                    network.obstacleStart.append(Int32(end))
                }
            }
        }
        lat.removeLast(count - points)
        lon.removeLast(count - points)
        network.obstacleLat = lat
        network.obstacleLon = lon
    }

    /// The output of `compact`. Each run is copied by 1 lane into its own stretch, so there is no
    /// lock.
    private struct Kept: @unchecked Sendable {
        let lat: UnsafeMutableBufferPointer<Double>
        let lon: UnsafeMutableBufferPointer<Double>
        let refs: UnsafeMutableBufferPointer<Int64>?
    }

    /// Limits the memory for the slots.
    private static let pointsPerStretch = 1 << 22
    private static let runsPerLane = 1 << 12

    /// Drops the points missing in `places`, and the runs too short without them. `kept` is called
    /// in order with each run kept and the end of its points. Returns the number of points kept.
    private static func compact(
        _ refs: [Int64],
        runs: [Int32],
        in places: NodePlaces,
        into out: Kept,
        progress: ProgressReport,
        kept: (Int, Int) -> Void
    ) -> Int {
        var slots = [Int64](repeating: -1, count: min(refs.count, pointsPerStretch))
        var total = 0
        var run = 0
        while run < runs.count - 1 {
            let stretch = run..<stretchEnd(from: run, runs: runs)
            let points = Int(runs[stretch.lowerBound])..<Int(runs[stretch.upperBound])
            if points.count > slots.count { slots = [Int64](repeating: -1, count: points.count) }
            lookUp(refs, points, in: places, into: &slots)
            var targets = countKept(runs: runs, stretch, slots: slots)
            for one in targets.indices {
                targets[one] = place(targets[one], total: &total)
                if targets[one] >= 0 { kept(stretch.lowerBound + one, total) }
            }
            copyKept(Stretch(runs: runs, range: stretch, slots: slots, targets: targets), refs, places, into: out)
            run = stretch.upperBound
            progress(Double(run) / Double(max(1, runs.count - 1)))
        }
        return total
    }

    /// `slots` start at the first point of the stretch. `targets` are the starts of the runs in the
    /// output, or -1 for a run dropped.
    private struct Stretch {
        let runs: [Int32]
        let range: Range<Int>
        let slots: [Int64]
        let targets: [Int]
    }

    /// As many whole runs as fit, and at least 1.
    private static func stretchEnd(from run: Int, runs: [Int32]) -> Int {
        let count = runs.count - 1
        let from = Int(runs[run])
        var last = run + 1
        while last < count, Int(runs[last + 1]) - from <= pointsPerStretch { last += 1 }
        return last
    }

    private static func lookUp(_ refs: [Int64], _ points: Range<Int>, in places: NodePlaces, into slots: inout [Int64])
    {
        refs.withUnsafeBufferPointer { all in
            slots.withUnsafeMutableBufferPointer { out in
                guard let into = out.baseAddress, !points.isEmpty else { return }
                places.slots(of: UnsafeBufferPointer(rebasing: all[points]), into: into)
            }
        }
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

    private static func countKept(runs: [Int32], _ stretch: Range<Int>, slots: [Int64]) -> [Int] {
        var counts = [Int](repeating: 0, count: stretch.count)
        let base = Int(runs[stretch.lowerBound])
        runs.withUnsafeBufferPointer { runs in
            slots.withUnsafeBufferPointer { slots in
                counts.withUnsafeMutableBufferPointer { counts in
                    // Each lane counts its own runs.
                    nonisolated(unsafe) let runs = runs, slots = slots, counts = counts
                    acrossLanes(stretch.count) { one in
                        let points = Self.slots(of: stretch.lowerBound + one, runs: runs, in: slots, from: base)
                        counts[one] = points.reduce(0) { $1 >= 0 ? $0 + 1 : $0 }
                    }
                }
            }
        }
        return counts
    }

    private static func copyKept(_ stretch: Stretch, _ refs: [Int64], _ places: NodePlaces, into out: Kept) {
        let base = Int(stretch.runs[stretch.range.lowerBound])
        let first = stretch.range.lowerBound, targets = stretch.targets
        refs.withUnsafeBufferPointer { refs in
            places.lat.withUnsafeBufferPointer { lat in
                places.lon.withUnsafeBufferPointer { lon in
                    stretch.runs.withUnsafeBufferPointer { runs in
                        stretch.slots.withUnsafeBufferPointer { slots in
                            // Each lane copies its own runs; the tables are only read.
                            nonisolated(unsafe) let refs = refs, lat = lat, lon = lon, runs = runs, slots = slots
                            acrossLanes(stretch.range.count) { one in
                                guard targets[one] >= 0 else { return }
                                let run = first + one
                                let points = Self.slots(of: run, runs: runs, in: slots, from: base)
                                var at = targets[one]
                                for i in 0..<points.count where points[i] >= 0 {
                                    let slot = Int(points[i])
                                    out.lat[at] = lat[slot]
                                    out.lon[at] = lon[slot]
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

    private static func acrossLanes(_ count: Int, _ body: @Sendable (Int) -> Void) {
        DispatchQueue.concurrentPerform(iterations: (count + runsPerLane - 1) / runsPerLane) { lane in
            for one in lane * runsPerLane..<min(count, (lane + 1) * runsPerLane) { body(one) }
        }
    }
}
