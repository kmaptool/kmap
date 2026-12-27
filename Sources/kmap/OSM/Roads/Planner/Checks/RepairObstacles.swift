import Foundation

/// The obstacles near the gaps, in the cells of a grid. Those of a region are millions, and few are
/// near a gap.
struct RepairObstacles {
    private static let perLane = 1 << 13

    let network: RoadNetwork
    /// By cell, the first points of the segments through it.
    private let grid: CellTable

    init(
        near ends: [RoadEnd],
        and places: [(lat: Double, lon: Double)] = [],
        in network: RoadNetwork,
        reach: Double
    ) {
        let wanted = RoadGrid.cells(
            roundLastSegmentsAt: ends,
            and: places,
            of: network,
            cell: RoadGrid.cellDegrees,
            reach: reach
        )
        // Joined in order, so that a cell has its segments as after a single walk.
        let count = network.obstacleCount, perLane = Self.perLane
        let lanes = (count + perLane - 1) / perLane
        let found = Locked([(keys: [Int64], points: [Int32])](repeating: ([], []), count: lanes))
        DispatchQueue.concurrentPerform(iterations: lanes) { lane in
            let part = Self.segments(of: lane * perLane..<min(count, (lane + 1) * perLane), in: network, within: wanted)
            found.withLock { $0[lane] = part }
        }
        let parts = found.withLock { $0 }
        grid = CellTable(keys: parts.flatMap(\.keys), values: parts.flatMap(\.points))
        self.network = network
    }

    /// The strictest obstacle between 2 points: a building, a fence or a gate, else the highest.
    /// The first one found might be a kerb before a fence.
    /// - Parameter level: of the road. What is over it or under it is not in its way.
    func between(
        _ p: (lat: Double, lon: Double),
        _ q: (lat: Double, lon: Double),
        at level: Int32
    ) -> RepairBlockage? {
        var worst: RepairBlockage?
        for obstacle in crossed(p, q, at: level) {
            let found = blockage(obstacle)
            if found.kind.isImpassable || found.isGate { return found }
            if worst.map(found.isHigher) ?? true { worst = found }
        }
        return worst
    }

    /// An obstacle that the last segment of a road moves over, or is on after its end moves from
    /// `origin` to `place`: one crossed more often then, or one between the 2 lines.
    /// - Parameter fixed: the other point of the segment.
    func swept(
        from origin: (lat: Double, lon: Double),
        to place: (lat: Double, lon: Double),
        fixed: (lat: Double, lon: Double),
        at level: Int32
    ) -> RepairBlockage? {
        let before = Set(crossed(origin, fixed, at: level))
        for obstacle in crossed(place, fixed, at: level) {
            guard before.contains(obstacle) else { return blockage(obstacle) }
            let line = network.obstaclePoints(of: obstacle).map(corner)
            if ObstacleCrossing.passes(line, place, fixed) > ObstacleCrossing.passes(line, origin, fixed) {
                return blockage(obstacle)
            }
        }
        var between: Int?
        // `visit` sees a cell to each side: so the lines are no more than a cell apart.
        let move = (lat: place.lat - origin.lat, lon: place.lon - origin.lon)
        let steps = max(1, (max(abs(move.lat), abs(move.lon)) / RoadGrid.cellDegrees).rounded(.up))
        for step in stride(from: 0, through: steps, by: 1) {
            let from = (lat: origin.lat + move.lat * step / steps, lon: origin.lon + move.lon * step / steps)
            visit(from, fixed) { a in
                let obstacle = network.obstacleOwning(point: a)
                guard between == nil, !before.contains(obstacle), isMet(obstacle, at: level) else { return }
                let isBetween = [a, a + 1].contains {
                    ObstacleCrossing.isInside(corner($0), of: (origin, place, fixed))
                }
                if isBetween { between = obstacle }
            }
        }
        return between.map(blockage)
    }

    /// The obstacles with a node in this very place, as a gate in a fence or a corner of a
    /// building. On any level: a node of 2 lines is where they meet.
    /// - Parameter level: of a road. Only what shuts the place to it, also between 2 nodes on its
    ///   level. A line that starts or stops there is no gate in it, but 2 of them frame an opening.
    ///   A corner of a building and a gate drawn as a line always count.
    func through(_ place: (lat: Double, lon: Double), closing level: Int32? = nil) -> [RepairBlockage] {
        var found: [RepairBlockage] = []
        var ends: [Int: RepairBlockage] = [:]
        for entry in near(place) {
            let a = Int(entry), corners = [a, a + 1].filter { isAt(place, corner: $0) }
            let isOnLine = level != nil && ObstacleCrossing.isOn(place, corner(a), corner(a + 1))
            // Few are, and the search for the obstacle takes longer.
            guard isOnLine || !corners.isEmpty else { continue }
            let obstacle = network.obstacleOwning(point: a)
            for at in corners {
                let hit = blockage(obstacle)
                if level != nil, hit.kind != .building, !hit.isGate, isOpenEnd(at, of: obstacle) {
                    ends[obstacle] = hit
                } else {
                    found.append(hit)
                }
            }
            if let level, isOnLine, isMet(obstacle, at: level) {
                found.append(blockage(obstacle))
            }
        }
        // By number, as a dictionary has no order.
        if ends.count > 1 { found += ends.sorted { $0.key < $1.key }.map(\.value) }
        return found
    }

    /// The cells of `wanted` that each segment passes through, with its first point.
    private static func segments(
        of obstacles: Range<Int>,
        in network: RoadNetwork,
        within wanted: CellTable
    ) -> (keys: [Int64], points: [Int32]) {
        var keys: [Int64] = [], points: [Int32] = []
        for obstacle in obstacles {
            let range = network.obstaclePoints(of: obstacle)
            guard range.count >= RoadNetwork.leastPoints else { continue }
            for a in range.lowerBound..<(range.upperBound - 1) {
                RoadGrid.cells(
                    network.obstacleLat[a],
                    network.obstacleLon[a],
                    network.obstacleLat[a + 1],
                    network.obstacleLon[a + 1],
                    RoadGrid.cellDegrees
                ) { key in
                    if wanted.contains(key) {
                        keys.append(key)
                        points.append(Int32(a))
                    }
                }
            }
        }
        return (keys, points)
    }

    /// The obstacles that the line from `p` to `q` crosses, each once.
    private func crossed(
        _ p: (lat: Double, lon: Double),
        _ q: (lat: Double, lon: Double),
        at level: Int32
    ) -> [Int] {
        var found: [Int] = []
        visit(p, q) { a in
            guard ObstacleCrossing.crosses(p, q, corner(a), corner(a + 1)) else { return }
            let obstacle = network.obstacleOwning(point: a)
            if !found.contains(obstacle), isMet(obstacle, at: level) { found.append(obstacle) }
        }
        return found
    }

    /// The first points of the segments near a line. One may come several times.
    private func visit(
        _ p: (lat: Double, lon: Double),
        _ q: (lat: Double, lon: Double),
        _ body: (Int) -> Void
    ) {
        RoadGrid.cells(p.lat, p.lon, q.lat, q.lon, RoadGrid.cellDegrees) { here in
            for dy in -1...1 {
                for dx in -1...1 {
                    for entry in grid.run(RoadGrid.neighbour(of: here, dy: dy, dx: dx)) { body(Int(entry)) }
                }
            }
        }
    }

    private func isMet(_ obstacle: Int, at level: Int32) -> Bool {
        let own = network.obstacleLevel[obstacle]
        return network.obstacleKind[obstacle] == ObstacleKind.railway.rawValue
            ? RoadLevel.meets(railway: own, level) : RoadLevel.meets(own, level)
    }

    /// The first points of the segments near a place, those of its own cell first. A place on the
    /// border of a cell may be on a line of the next.
    private func near(_ place: (lat: Double, lon: Double)) -> [Int32] {
        let here = RoadGrid.key(place.lat, place.lon, RoadGrid.cellDegrees)
        var points = Array(grid.run(here)), known = Set(points)
        for dy in -1...1 {
            for dx in -1...1 {
                for point in grid.run(RoadGrid.neighbour(of: here, dy: dy, dx: dx)) where known.insert(point).inserted {
                    points.append(point)
                }
            }
        }
        return points
    }

    private func isAt(_ place: (lat: Double, lon: Double), corner: Int) -> Bool {
        abs(network.obstacleLat[corner] - place.lat) <= ObstacleCrossing.grazing
            && abs(network.obstacleLon[corner] - place.lon) <= ObstacleCrossing.grazing
    }

    private func corner(_ point: Int) -> (Double, Double) { (network.obstacleLat[point], network.obstacleLon[point]) }

    private func blockage(_ obstacle: Int) -> RepairBlockage {
        RepairBlockage(
            kind: ObstacleKind(rawValue: network.obstacleKind[obstacle]) ?? .barrier,
            word: network.vocabulary[Int(network.obstacleWord[obstacle])],
            height: network.obstacleHeight[obstacle]
        )
    }

    /// Whether `point` is the first or the last of a line that is not closed.
    private func isOpenEnd(_ point: Int, of obstacle: Int) -> Bool {
        let points = network.obstaclePoints(of: obstacle)
        let first = points.lowerBound, last = points.upperBound - 1
        guard point == first || point == last else { return false }
        return network.obstacleLat[first] != network.obstacleLat[last]
            || network.obstacleLon[first] != network.obstacleLon[last]
    }
}
