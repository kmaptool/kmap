import Foundation

/// The routes round the ends in question. The road network of a country does not fit in memory as a
/// graph, and a way further than the longest detour from every end is of no use.
struct LocalGraph {
    /// Metres. A longer way round is no route.
    static let longestDetour = 400.0
    /// About 550 m, wider than a detour.
    private static let coarseDegrees = 0.005

    private var index: [Int64: Int32] = [:]
    /// The edges of node `i` in the extract are `firstEdge[i]..<firstEdge[i + 1]` of `edgeNode` and
    /// `edgeStep`: a list per node would be an allocation each. Int, as Int32 would overflow in a
    /// large region.
    private var firstEdge: [Int] = [0]
    private var edgeNode: [Int32] = []
    private var edgeStep: [Double] = []
    /// Those of the repairs: few, so a list per node.
    private var added: [[(node: Int32, step: Double)]] = []

    /// The least distance to a node, and the search that found it. Stamped and not cleared: a
    /// search meets few of the nodes.
    private var best: [Double] = []
    private var stamp: [Int32] = []
    private var currentStamp: Int32 = 0

    /// - Parameter limit: the metres between an end and its landing.
    init(network: RoadNetwork, around ends: [RoadEnd], limit: Double = 0) {
        // The nodes of a detour are in an ellipse round the end and the landing. Far north a coarse
        // cell is narrower than that from east to west.
        let wanted = RoadGrid.cells(
            around: ends,
            of: network,
            cell: Self.coarseDegrees,
            reach: (Self.longestDetour + limit) / 2
        )
        // The nodes have the numbers of a single walk.
        let lanes = Self.segments(of: network, startingIn: wanted)
        let count = lanes.reduce(0) { $0 + $1.count }
        var joints: [(a: Int32, b: Int32)] = []
        joints.reserveCapacity(count)
        var degree: [Int32] = []
        for lane in lanes {
            for start in lane {
                let a = Int(start)
                let i = slot(network.refs[a], counting: &degree), j = slot(network.refs[a + 1], counting: &degree)
                degree[Int(i)] += 1
                degree[Int(j)] += 1
                joints.append((i, j))
            }
        }
        firstEdge = [Int](repeating: 0, count: degree.count + 1)
        for node in degree.indices { firstEdge[node + 1] = firstEdge[node] + Int(degree[node]) }
        var next = Array(firstEdge.dropLast())
        edgeNode = [Int32](repeating: 0, count: count * 2)
        edgeStep = [Double](repeating: 0, count: count * 2)
        var at = 0
        for lane in lanes {
            for start in lane {
                let a = Int(start), b = a + 1
                let lat = network.lat[a], kx = GroundMetres.perLonDegree(at: lat)
                let metres = GroundMetres.distance(lat, network.lon[a], network.lat[b], network.lon[b], kx)
                let (i, j) = joints[at]
                at += 1
                edgeNode[next[Int(i)]] = j
                edgeStep[next[Int(i)]] = metres
                next[Int(i)] += 1
                edgeNode[next[Int(j)]] = i
                edgeStep[next[Int(j)]] = metres
                next[Int(j)] += 1
            }
        }
    }

    /// For the repairs, so that a later gap is judged with the earlier ones closed. 0 metres are
    /// between 2 nodes that are 1 now: the network still has both.
    mutating func link(_ a: Int64, _ b: Int64, _ metres: Double) {
        let i = slot(a), j = slot(b)
        added[Int(i)].append((node: j, step: metres))
        added[Int(j)].append((node: i, step: metres))
    }

    /// The shortest distance from a node to a place between 2 others, or nil past `cap`.
    /// - Parameter rests: the metres from each of the 2 to the place.
    mutating func detour(
        from source: Int64,
        to targets: (Int64, Int64),
        rests: (Double, Double) = (0, 0),
        cap: Double
    ) -> Double? {
        guard let start = index[source] else { return nil }
        let first = index[targets.0], second = index[targets.1]
        guard first != nil || second != nil else { return nil }

        currentStamp += 1
        let mark = currentStamp
        best[Int(start)] = 0
        stamp[Int(start)] = mark

        var queue = SearchHeap()
        queue.push(0, start)
        var shortest = Double.infinity
        while let (distance, node) = queue.pop() {
            if distance > cap || distance >= shortest { break }
            if node == first { shortest = min(shortest, distance + rests.0) }
            if node == second { shortest = min(shortest, distance + rests.1) }
            if stamp[Int(node)] == mark, distance > best[Int(node)] { continue }
            for edge in builtEdges(of: node) {
                reach(edgeNode[edge], distance + edgeStep[edge], mark, &queue)
            }
            for edge in added[Int(node)] { reach(edge.node, distance + edge.step, mark, &queue) }
        }
        return shortest <= cap ? shortest : nil
    }

    /// The number of a node while the graph is built.
    private mutating func slot(_ ref: Int64, counting degree: inout [Int32]) -> Int32 {
        if let known = index[ref] { return known }
        let made = Int32(degree.count)
        index[ref] = made
        degree.append(0)
        added.append([])
        best.append(.infinity)
        stamp.append(0)
        return made
    }

    /// The first point of every segment that starts in a wanted cell, by lane.
    private static func segments(of network: RoadNetwork, startingIn wanted: CellTable) -> [[Int32]] {
        let ways = network.wayCount
        let lanes = (ways + RoadNetwork.waysPerLane - 1) / RoadNetwork.waysPerLane
        let found = Locked([[Int32]](repeating: [], count: lanes))
        DispatchQueue.concurrentPerform(iterations: lanes) { lane in
            var starts: [Int32] = []
            for way in lane * RoadNetwork.waysPerLane..<min(ways, (lane + 1) * RoadNetwork.waysPerLane) {
                let range = network.points(of: way)
                for a in range.lowerBound..<(range.upperBound - 1)
                where wanted.contains(RoadGrid.key(network.lat[a], network.lon[a], coarseDegrees)) {
                    starts.append(Int32(a))
                }
            }
            found.withLock { $0[lane] = starts }
        }
        return found.withLock { $0 }
    }

    private mutating func slot(_ ref: Int64) -> Int32 {
        if let known = index[ref] { return known }
        let made = Int32(added.count)
        index[ref] = made
        added.append([])
        best.append(.infinity)
        stamp.append(0)
        return made
    }

    /// None for a node of the repairs.
    @inline(__always)
    private func builtEdges(of node: Int32) -> Range<Int> {
        let node = Int(node)
        guard node + 1 < firstEdge.count else { return 0..<0 }
        return firstEdge[node]..<firstEdge[node + 1]
    }

    @inline(__always)
    private mutating func reach(_ node: Int32, _ through: Double, _ mark: Int32, _ queue: inout SearchHeap) {
        let at = Int(node)
        if stamp[at] != mark || through < best[at] {
            stamp[at] = mark
            best[at] = through
            queue.push(through, node)
        }
    }
}
