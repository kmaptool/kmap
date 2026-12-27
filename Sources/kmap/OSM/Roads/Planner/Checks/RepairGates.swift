import Foundation

/// The checks of a gap before its repair, in a fixed order: gates and dead ends, an obstacle
/// between the ends, parallel lines, the ground.
struct RepairGates {
    let obstacles: RepairObstacles
    let alongside: AlongsideCheck
    /// Nil without elevation.
    let ground: RepairGround?
    let bridging: Bool

    private var network: RoadNetwork { obstacles.network }

    func answer(_ gap: RepairGap) -> RepairGateAnswer {
        if let verdict = shut(gap) { return .refused(verdict) }
        var blockage = obstacles.between(gap.here, gap.landing.place, at: level(of: gap))
        if let hit = blockage, let verdict = refusal(by: hit) { return .refused(verdict) }
        if alongside.runs(gap) { return .refused(.alongside) }
        if let steep = ground?.between(gap.here, gap.landing.place, metres: gap.distance) {
            if !bridging { return .refused(.stopped(steep.word)) }
            if steep.isTooHigh { return .refused(.tooHigh(steep.word)) }
            blockage = blockage ?? steep
        }
        return .open(blockage)
    }

    /// Whether nothing shuts the place where 2 roads cross.
    func isOpen(_ crossing: RoadCrossing) -> Bool {
        shut(crossing.place, to: [crossing.first.way, crossing.other.way], at: RoadLevel.ground) == nil
    }

    /// Whether the end of a gap and the loose end at `point` may both move to `place`. Not where
    /// the other end or the place is on an obstacle, as a gate in a fence or a corner of a wall.
    func letsMeet(
        _ gap: RepairGap,
        _ point: Int,
        at place: (lat: Double, lon: Double),
        after edits: RepairEdits
    ) -> Bool {
        let other = (lat: network.lat[point], lon: network.lon[point])
        let otherEnd = RoadEnd(way: gap.candidate.line.way, atEnd: point != gap.otherRange.lowerBound)
        let roads = [gap.ref, network.refs[point]].flatMap(edits.roads)
        return [other, place].allSatisfy { place in
            [nil, level(of: gap)].allSatisfy { obstacles.through(place, closing: $0).isEmpty }
        }
            && [gap.here, other].allSatisfy { from in
                obstacles.between(from, place, at: level(of: gap)) == nil
                    && ground?.between(from, place, metres: gap.metres(from, place)) == nil
            }
            && swept(roads.contains(otherEnd) ? roads : roads + [otherEnd], to: place, after: edits.plan) == nil
    }

    /// An obstacle that is on the other side of the last segment of a road, as planned, after its
    /// end moves.
    /// - Parameter roads: those that end in the node that moves.
    func swept(_ roads: [RoadEnd], to place: (lat: Double, lon: Double), after plan: RepairPlan) -> RepairBlockage? {
        for road in roads {
            let end = network.point(of: road)
            let last = RepairSegment(of: road.way, from: road.atEnd ? end - 1 : end, in: network, after: plan).joints
            let (now, fixed) = road.atEnd ? (last[last.count - 1], last[last.count - 2]) : (last[0], last[1])
            let level = network.level[Int(road.way)]
            if let hit = obstacles.swept(from: now.place, to: place, fixed: fixed.place, at: level) { return hit }
        }
        return nil
    }

    private func shut(_ gap: RepairGap) -> RepairVerdict? {
        for place in [gap.here, gap.landing.place] {
            let ways = [gap.candidate.end.way, gap.candidate.line.way]
            if let verdict = shut(place, to: ways, at: level(of: gap)) { return verdict }
        }
        // A gate mapped as a node of the road: the end itself, or the node it would land on.
        let nodes = [gap.segment, gap.segment + 1]
        if network.gates.contains(gap.ref)
            || nodes.contains(where: { network.gates.contains(network.refs[$0]) && isLanding($0, of: gap) })
        {
            return .stopped("gate")
        }
        // A mapped dead end takes no join from another line either.
        if nodes.contains(where: { network.noExit.contains(network.refs[$0]) && isLanding($0, of: gap) }) {
            return .deadEnd
        }
        return nil
    }

    /// A place on a fence or a building is a gate or a door: private ground or indoors. A building
    /// passage is a street and may meet the wall it runs through.
    private func shut(_ place: (lat: Double, lon: Double), to ways: [Int32], at level: Int32) -> RepairVerdict? {
        let isPassage = ways.contains { network.passages.contains(network.wayID[Int($0)]) }
        let through = obstacles.through(place, closing: level)
        if !isPassage, through.contains(where: { $0.kind == .building }) { return .stopped("building") }
        if through.contains(where: { $0.kind == .fence }) { return .stopped("fence") }
        // A gate drawn as a line of its own across the way.
        return through.first(where: \.isGate).map { .stopped($0.word) }
    }

    /// Only lines of 1 level are joined.
    private func level(of gap: RepairGap) -> Int32 { network.level[Int(gap.candidate.end.way)] }

    private func isLanding(_ point: Int, of gap: RepairGap) -> Bool {
        gap.metres((network.lat[point], network.lon[point]), gap.landing.place) <= RepairGap.slip
    }

    private func refusal(by hit: RepairBlockage) -> RepairVerdict? {
        if hit.isGate { return .stopped(hit.word) }
        if hit.kind.isImpassable { return .stopped(hit.kind == .fence ? "fence" : hit.word) }
        if !bridging { return .stopped(hit.word) }
        return hit.isTooHigh ? .tooHigh(hit.word) : nil
    }
}
