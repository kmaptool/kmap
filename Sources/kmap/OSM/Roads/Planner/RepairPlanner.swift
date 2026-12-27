import Foundation

/// Finds the gaps that are broken junctions and plans their repair.
struct RepairPlanner {
    /// Weighted by seconds on Germany.
    private enum Step: Hashable, Sendable {
        case tables, decide
    }

    private static let course = ProgressCourse<Step>([(.tables, 9.9), (.decide, 2.1)])
    private static let reportEvery = 4096

    let network: RoadNetwork
    let terrain: Terrain?
    /// Whether a gap with an obstacle in it is closed by a link.
    let bridging: Bool
    /// Metres.
    let limit: Double
    /// The repairs of the regions before. Called when the tables are ready, as it may wait for
    /// them.
    var earlier: () -> RegionRepairs = { RegionRepairs() }
    /// True ends the plan where it is.
    var shouldStop: () -> Bool = { false }
    var inventedIDBase = InventedIDs.slice(ofRegion: 0).lowerBound
    var progress = ProgressReport.silent
    let onePlace: OnePlace

    func plan(_ candidates: [RepairCandidate], loose: LooseEnds) -> RepairPlan {
        let obstacles = RepairObstacles(
            near: candidates.map(\.end),
            and: onePlace.allCrossings.map(\.place),
            in: network,
            reach: limit
        )
        let gates = RepairGates(
            obstacles: obstacles,
            alongside: AlongsideCheck(network: network, limit: limit),
            ground: terrain.map(RepairGround.init),
            bridging: bridging
        )
        let graph = LocalGraph(network: network, around: candidates.map(\.end), limit: limit)
        let followers = network.followers(among: nodes(at: candidates))
        let earlier = earlier()
        var edits = RepairEdits(
            network: network,
            graph: graph,
            firstID: inventedIDBase,
            ends: candidates.map(\.end),
            followers: followers,
            earlier: earlier.changes
        )
        for node in onePlace.doubled { edits.unite(node) }
        for node in onePlace.touching { edits.attach(node) }
        for crossing in onePlace.crossings where gates.isOpen(crossing) { edits.join(crossing) }
        let judged = candidates.filter { IDSearch.holds(network.refs[network.point(of: $0.end)], in: earlier.judged) }
        var loose = loose
        loose.forget(judged.map(\.end))
        let candidates = candidates.filter { loose.isLoose[LooseEnds.slot($0.end)] }
        let deciding = progress.part(.decide, of: Self.course)
        for (at, candidate) in RepairOrder(network: network).sorted(candidates).enumerated() {
            if at % Self.reportEvery == 0, shouldStop() { break }
            let verdict = decide(candidate, &edits, gates: gates, loose: loose)
            edits.plan.counts[verdict, default: 0] += 1
            edits.plan.decisions.append(RepairDecision(candidate: candidate, verdict: verdict))
            if at % Self.reportEvery == 0 {
                deciding(Double(at) / Double(candidates.count))
            }
        }
        // Their ends may have been left as they are, or joined to another line.
        for crossing in onePlace.crossingsAtEnds where gates.isOpen(crossing) { edits.join(crossing) }
        edits.plan.routeOutlines = network.routeOutlines
        edits.plan.finish()
        return edits.plan
    }

    /// Those that a merge may take.
    private func nodes(at candidates: [RepairCandidate]) -> Set<Int64> {
        var nodes = Set(onePlace.doubled.flatMap { [$0.gone, $0.kept] })
        for candidate in candidates {
            let segment = Int(candidate.line.segment)
            nodes.formUnion([network.point(of: candidate.end), segment, segment + 1].map { network.refs[$0] })
        }
        return nodes
    }

    /// Returns the verdict, which is in the plan then.
    private func decide(
        _ candidate: RepairCandidate,
        _ edits: inout RepairEdits,
        gates: RepairGates,
        loose: LooseEnds
    ) -> RepairVerdict {
        guard let gap = RepairGap(candidate, in: network, after: edits.plan) else { return .sameNode }
        // The line was moved away.
        guard gap.distance <= limit else { return .wouldPull }
        let blockage: RepairBlockage?
        switch gates.answer(gap) {
        case .refused(let verdict): return verdict
        case .open(let found): blockage = found
        }
        // With a route round the gap, a join would be a shortcut that is not on the ground.
        if edits.hasWayRound(gap) { return .alreadyJoined }
        if let blockage {
            edits.bridge(gap, over: blockage)
            return .bridged(blockage.word)
        }
        // An end on a kerb, a wall or a pier is a node of that line too, which would move with
        // it. The road is lengthened instead.
        if gap.distance > RepairGap.slip, let held = gates.obstacles.through(gap.here).first {
            edits.extend(gap)
            return .extended(held.word)
        }
        // 2 loose ends get 1 shared node.
        if let partner = loosePartner(of: gap, loose: loose, edits: edits, gates: gates) {
            guard !edits.isBarrier(gap.ref) || !edits.isBarrier(network.refs[partner]) else {
                // Each stays on its road.
                edits.extend(gap)
                return .extended("barrier")
            }
            edits.merge(gap, withPoint: partner)
            return .joined
        }
        // The road would swing over something on its way. It is lengthened as well.
        if gap.distance > RepairGap.slip, !edits.isFixed(gap.ref),
            let hit = gates.swept(edits.roads(at: gap.ref), to: gap.landing.place, after: edits.plan)
        {
            edits.extend(gap)
            return .extended(hit.word)
        }
        guard edits.isFixed(gap.ref), gap.distance > RepairGap.touching else {
            edits.attach(gap)
            return .joined
        }
        // The line that the end is in would bend with it, and a longer piece of road would be seen.
        guard gap.distance <= RepairGap.slip else { return .wouldPull }
        edits.extend(gap)
        return .joined
    }

    /// The point of the loose end of the other line, within reach and not yet changed.
    private func loosePartner(
        of gap: RepairGap,
        loose: LooseEnds,
        edits: RepairEdits,
        gates: RepairGates
    ) -> Int? {
        // The nearer end of a segment first, as both may be in reach.
        let points = [gap.segment, gap.segment + 1]
        for point in gap.landing.along > 0.5 ? points.reversed() : points {
            let isFirst = point == gap.otherRange.lowerBound
            let end = RoadEnd(way: gap.candidate.line.way, atEnd: !isFirst)
            guard isFirst || point == gap.otherRange.upperBound - 1,
                loose.isLoose[LooseEnds.slot(end)], edits.isFree(network.refs[point])
            else { continue }
            let apart = gap.metres((network.lat[point], network.lon[point]), gap.here)
            if apart <= limit, !isJoinedInPlace(gap, partnerAt: apart, edits),
                !edits.wouldFold(gap, withPoint: point),
                gates.letsMeet(gap, point, at: edits.meeting(gap, withPoint: point), after: edits)
            {
                return point
            }
        }
        return nil
    }

    /// A fixed end can only join a line it is on.
    private func isJoinedInPlace(_ gap: RepairGap, partnerAt apart: Double, _ edits: RepairEdits) -> Bool {
        guard !edits.isFixed(gap.ref) || gap.distance <= RepairGap.touching else { return false }
        return RepairOrder.isJoinedInPlace(gap.distance, partnerAt: apart)
    }
}
