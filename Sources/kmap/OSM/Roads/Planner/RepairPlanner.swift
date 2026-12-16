import Foundation

/// Finds the gaps that are broken junctions and plans their repair. The checks have a fixed order:
/// an obstacle between the ends, parallel lines, the ground, an existing route.
struct RepairPlanner {
    static let halfTurnDegrees = 180.0
    /// Metres. In a smaller gap the lines touch already.
    static let touching = 0.05
    /// Metres of the longest detour that counts as a route.
    static let search = 400.0
    /// Metres. A smaller gap is closed whatever the detour: at the finest zoom a coordinate unit is
    /// 2.39 m of latitude, so the gap is not visible on the device.
    static let slip = 1.0
    static let cliffDegrees = 50.0
    /// Metres that the ground may sink between the ends, and that one end may be above the other.
    static let dip = 6.0
    static let step = 8.0
    /// Metres. No link is drawn over a higher obstacle.
    static let tooHigh = 2.0
    /// Metres. The DEM is too coarse for a smaller gap.
    static let groundMinimum = 2.0
    /// Below this angle, and not at an end of the other line, a way may run alongside it.
    static let shallowDegrees = 20.0
    static let nearStart = 0.02, nearEnd = 0.98
    /// Metres of the way that `stillBeside` checks, and the least it needs.
    static let lookBack = 30.0
    static let stubLength = 10.0
    /// The one on the other line and the middle.
    private static let nodesPerBridge = 2

    struct Blockage {
        var kind: ObstacleKind
        var word: String
        var height: Float
    }

    let network: RoadNetwork
    let terrain: Terrain?
    let bridging: Bool
    let limit: Double
    var inventedIDBase = InventedIDs.slice(ofRegion: 0).lowerBound
    var progress = ProgressReport.silent

    /// Weighted by seconds on Germany.
    private enum Step: Hashable, Sendable {
        case tables, decide
    }

    private static let course = ProgressCourse<Step>([(.tables, 9.9), (.decide, 2.1)])
    private static let reportEvery = 4096

    func plan(_ candidates: [RoadRepair.Candidate], loose: [Bool]) -> RepairPlan {
        let obstacles = obstacleGrid(near: candidates)
        var state = Planning(graph: LocalGraph(network: network, around: candidates))
        let deciding = progress.part(.decide, of: Self.course)
        for (at, candidate) in RepairOrder(network: network).sorted(candidates).enumerated() {
            let verdict = decide(candidate, &state, obstacles: obstacles, loose: loose)
            note(&state.plan, verdict, candidate)
            if at % Self.reportEvery == 0 {
                deciding(Double(at) / Double(candidates.count))
            }
        }
        // Chains are flattened, so that 1 substitution in the writer is enough.
        for (gone, first) in state.plan.merges {
            var stands = first
            while let next = state.plan.merges[stands] { stands = next }
            state.plan.merges[gone] = stands
        }
        return state.plan
    }

    private struct Planning {
        var plan = RepairPlan()
        var graph: LocalGraph
        /// Ends put into another line. Such a node joins 2 lines and is not loose for a third.
        var placed = Set<Int64>()
    }

    /// A candidate after the changes planned before it.
    struct Gap {
        let candidate: RoadRepair.Candidate
        /// The point of the end, and the nearest segment of the other line.
        let at: Int
        let segment: Int
        let otherRange: Range<Int>
        /// The node of the end, or the one it was merged into.
        let ref: Int64
        let ends: (Int64, Int64)
        /// `origin` is the place of the end in the extract, `here` is after the moves.
        let origin: (lat: Double, lon: Double)
        let here: (lat: Double, lon: Double)
        let a: (lat: Double, lon: Double)
        let b: (lat: Double, lon: Double)
        let landing: (lat: Double, lon: Double)
        let kx: Double

        var distance: Double { candidate.distance }
        /// Metres from `here` to the segment, and where along it.
        var projected: (away: Double, along: Double) {
            RoadRepair.project(here.lat, here.lon, a.lat, a.lon, b.lat, b.lon, kx)
        }
        /// The number of the segment in the other line.
        var offset: Int32 { Int32(segment - otherRange.lowerBound) }
    }

    /// Nil where the end is already a node of the segment.
    private func gap(for candidate: RoadRepair.Candidate, in plan: RepairPlan) -> Gap? {
        let range = network.points(of: Int(candidate.way))
        let at = candidate.atEnd ? range.upperBound - 1 : range.lowerBound
        let segment = Int(candidate.segment)
        // An end merged before may still be short of a third line.
        var ref = network.refs[at]
        while let stands = plan.merges[ref] { ref = stands }
        let ends = (network.refs[segment], network.refs[segment + 1])
        if ref == ends.0 || ref == ends.1 { return nil }
        if plan.inserts[candidate.otherWay]?.contains(where: { $0.node == ref }) == true { return nil }

        let origin = (lat: network.lat[at], lon: network.lon[at])
        let a = (lat: network.lat[segment], lon: network.lon[segment])
        let b = (lat: network.lat[segment + 1], lon: network.lon[segment + 1])
        return Gap(
            candidate: candidate,
            at: at,
            segment: segment,
            otherRange: network.points(of: Int(candidate.otherWay)),
            ref: ref,
            ends: ends,
            origin: origin,
            here: plan.moves[ref].map { ($0.lat, $0.lon) } ?? origin,
            a: a,
            b: b,
            landing: (a.lat + candidate.along * (b.lat - a.lat), a.lon + candidate.along * (b.lon - a.lon)),
            kx: RoadRepair.metresPerLonDegree(at: origin.lat)
        )
    }

    /// Returns the name of the decision, which is in the plan then.
    private func decide(
        _ candidate: RoadRepair.Candidate,
        _ state: inout Planning,
        obstacles: CellTable,
        loose: [Bool]
    ) -> String {
        guard let gap = gap(for: candidate, in: state.plan) else { return Verdict.sameNode }
        let blockage: Blockage?
        switch stopped(gap, obstacles: obstacles) {
        case .refused(let reason): return reason
        case .allowed(let found): blockage = found
        }
        // With a route round the gap, a join would be a shortcut that is not on the ground.
        if state.graph.detour(from: gap.ref, to: gap.ends, cap: Self.search) != nil, gap.distance > Self.slip {
            return Verdict.alreadyJoined
        }
        // An end on a kerb, a wall or a pier is a node of that line too, which would move with
        // it. The road is lengthened instead.
        if blockage == nil, gap.distance > Self.slip, state.plan.moves[gap.ref] == nil,
            let held = obstaclesThrough(
                gap.origin.lat,
                gap.origin.lon,
                grid: obstacles,
                cell: RoadRepair.cellDegrees
            ).first
        {
            extend(gap, &state)
            return Verdict.extended(held.word)
        }
        if let hit = blockage {
            bridge(gap, over: hit, &state)
            return Verdict.bridged(hit.word)
        }
        // 2 loose ends get 1 shared node. Not where the other end is a node of an obstacle too,
        // as a gate in a fence or a corner of a wall.
        if let partner = loosePartner(of: gap, loose: loose, state: state),
            !isObstacleVertex(
                network.lat[partner.point],
                network.lon[partner.point],
                grid: obstacles,
                cell: RoadRepair.cellDegrees
            )
        {
            merge(gap, with: partner, &state)
            return Verdict.joined
        }
        return attach(gap, &state)
    }

    /// The next id for a new node.
    private func invented(_ state: Planning) -> Int64 {
        inventedIDBase + Int64(state.plan.bridges.count + state.plan.extensions.count) * Int64(Self.nodesPerBridge)
    }

    /// Lengthens the way to the other line. The end stays on its obstacle.
    private func extend(_ gap: Gap, _ state: inout Planning) {
        // A node of the other line in this place is used, not a second one made.
        let along = gap.candidate.along
        let vertex = along <= 0 ? gap.segment : along >= 1 ? gap.segment + 1 : nil
        let node = vertex.map { network.refs[$0] } ?? invented(state)
        if vertex == nil { state.plan.extensions.append((node: node, lat: gap.landing.lat, lon: gap.landing.lon)) }
        let own = network.points(of: Int(gap.candidate.way))
        state.plan.inserts[gap.candidate.way, default: []].append(
            (
                segment: Int32(gap.candidate.atEnd ? own.count - 1 : 0),
                along: gap.candidate.atEnd ? 1 : RepairPlan.before,
                node: node
            )
        )
        if vertex == nil {
            insert(node, into: gap, at: gap.landing, along: along, &state)
        } else {
            state.placed.insert(gap.ref)
            link(&state.graph, gap.ref, gap.ends, gap.landing, gap.a, gap.b)
        }
    }

    /// Adds a link over the obstacle, to a new node on the other line.
    private func bridge(_ gap: Gap, over hit: Blockage, _ state: inout Planning) {
        let node = invented(state)
        state.plan.bridges.append(
            RepairPlan.Bridge(
                node: node,
                lat: gap.landing.lat,
                lon: gap.landing.lon,
                end: gap.ref,
                word: hit.word,
                height: hit.height,
                length: gap.distance,
                middle: ((gap.origin.lat + gap.landing.lat) / 2, (gap.origin.lon + gap.landing.lon) / 2),
                way: gap.candidate.otherWay,
                segment: gap.offset,
                along: gap.candidate.along
            )
        )
        insert(node, into: gap, at: gap.landing, along: gap.candidate.along, &state)
    }

    /// The 2 ends become 1 node, halfway between.
    private func merge(_ gap: Gap, with partner: (point: Int, ref: Int64), _ state: inout Planning) {
        // A node moved before joins 2 lines, and another move would shift one of them.
        if gap.distance > Self.touching && state.plan.moves[gap.ref] == nil {
            state.plan.moves[gap.ref] = (
                (gap.here.lat + network.lat[partner.point]) / 2,
                (gap.here.lon + network.lon[partner.point]) / 2
            )
        }
        state.plan.merges[partner.ref] = gap.ref
        state.graph.adopt(partner.ref, into: gap.ref)
    }

    /// Puts the end into the other line, moved onto it where it is short.
    private func attach(_ gap: Gap, _ state: inout Planning) -> String {
        var landing = gap.landing
        var along = gap.candidate.along
        // A node moved before may be off the third line, which would bend to it.
        if state.plan.moves[gap.ref] != nil {
            let (away, t) = gap.projected
            if away > Self.touching { return Verdict.wouldPull }
            landing = gap.here
            along = t
        } else if gap.distance > Self.touching {
            state.plan.moves[gap.ref] = landing
        }
        insert(gap.ref, into: gap, at: landing, along: along, &state)
        return Verdict.joined
    }

    private func insert(
        _ node: Int64,
        into gap: Gap,
        at landing: (lat: Double, lon: Double),
        along: Double,
        _ state: inout Planning
    ) {
        state.plan.inserts[gap.candidate.otherWay, default: []].append(
            (segment: gap.offset, along: along, node: node)
        )
        state.placed.insert(gap.ref)
        link(&state.graph, gap.ref, gap.ends, landing, gap.a, gap.b)
    }

    /// An end moved before can only join a line it is on.
    private func isJoinedInPlace(_ gap: Gap, partnerAt apart: Double, _ plan: RepairPlan) -> Bool {
        let away = gap.projected.away
        guard plan.moves[gap.ref] == nil || away <= Self.touching else { return false }
        return RepairOrder.isJoinedInPlace(away, partnerAt: apart)
    }

    /// The loose end of the other line, within reach and not yet moved or merged.
    private func loosePartner(of gap: Gap, loose: [Bool], state: Planning) -> (point: Int, ref: Int64)? {
        let other = Int(gap.candidate.otherWay)
        // The nearer end of a segment first, as both may be in reach.
        let points = [gap.segment, gap.segment + 1]
        for point in gap.candidate.along > 0.5 ? points.reversed() : points {
            let isEnd = point == gap.otherRange.lowerBound || point == gap.otherRange.upperBound - 1
            let slot = other * RoadRepair.endsPerWay + (point == gap.otherRange.lowerBound ? 0 : 1)
            let candidateRef = network.refs[point]
            let dx = (network.lon[point] - gap.here.lon) * gap.kx
            let dy = (network.lat[point] - gap.here.lat) * RoadRepair.metresPerDegree
            let apart = (dx * dx + dy * dy).squareRoot()
            // A gate and a mapped dead end are not joined.
            if isEnd, loose[slot], state.plan.moves[candidateRef] == nil,
                !network.gates.contains(candidateRef), !network.noExit.contains(candidateRef),
                state.plan.merges[candidateRef] == nil, !state.placed.contains(candidateRef),
                apart <= limit, !isJoinedInPlace(gap, partnerAt: apart, state.plan)
            {
                return (point, candidateRef)
            }
        }
        return nil
    }

    private func note(_ plan: inout RepairPlan, _ reason: String, _ candidate: RoadRepair.Candidate) {
        plan.counts[reason, default: 0] += 1
        plan.trace.append(
            String(
                format: "%ld %ld %.3f %@",
                network.wayID[Int(candidate.way)],
                network.wayID[Int(candidate.otherWay)],
                candidate.distance,
                reason
            )
        )
    }

    /// Adds the repair to the graph. Without it each end in a row at 1 line would have no route.
    private func link(
        _ graph: inout LocalGraph,
        _ node: Int64,
        _ ends: (Int64, Int64),
        _ q: (Double, Double),
        _ a: (Double, Double),
        _ b: (Double, Double)
    ) {
        let kq = RoadRepair.metresPerLonDegree(at: q.0)
        for (ref, point) in [(ends.0, a), (ends.1, b)] {
            let dx = (point.1 - q.1) * kq, dy = (point.0 - q.0) * RoadRepair.metresPerDegree
            graph.link(node, ref, (dx * dx + dy * dy).squareRoot())
        }
    }
}
