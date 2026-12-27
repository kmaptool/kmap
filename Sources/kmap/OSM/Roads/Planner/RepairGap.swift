import Foundation

/// A candidate after the changes planned before it.
struct RepairGap {
    /// Metres. In a smaller gap the lines touch already.
    static let touching = 0.05
    /// Metres. A smaller gap is closed but where a way round is as short: at the finest zoom a
    /// coordinate unit is 2.39 m of latitude, so the gap is not visible on the device.
    static let slip = 1.0

    let candidate: RepairCandidate
    /// The point of the end, and the first one of the nearest segment.
    let at: Int
    let segment: Int
    let otherRange: Range<Int>
    /// The node of the end, or the one it was merged into.
    let ref: Int64
    /// The place of the end.
    let here: (lat: Double, lon: Double)
    let line: RepairSegment
    let landing: RepairLanding
    let kx: Double

    /// Nil where the end is already a node of the line, as a mapped one or after a merge.
    init?(_ candidate: RepairCandidate, in network: RoadNetwork, after plan: RepairPlan) {
        at = network.point(of: candidate.end)
        segment = Int(candidate.line.segment)
        // An end merged before may still be short of a third line.
        let ref = plan.standing(network.refs[at])
        let line = RepairSegment(of: candidate.line.way, from: segment, in: network, after: plan)
        otherRange = network.points(of: Int(candidate.line.way))
        let isOwn = candidate.end.way == candidate.line.way
        let has =
            isOwn
            ? line.joints.contains { $0.ref == ref } || plan.hasPut(ref, into: candidate.line.way)
            : plan.has(ref, in: candidate.line.way, of: network)
        if has { return nil }
        self.ref = ref
        self.candidate = candidate
        self.line = line
        here = plan.moves[ref] ?? (network.lat[at], network.lon[at])
        kx = GroundMetres.perLonDegree(at: here.lat)
        landing = line.landing(from: here, kx)
    }

    var distance: Double { landing.distance }

    /// The number of the segment in the other line.
    var offset: Int32 { Int32(segment - otherRange.lowerBound) }

    /// Metres between 2 places near the gap.
    func metres(_ one: (lat: Double, lon: Double), _ other: (lat: Double, lon: Double)) -> Double {
        GroundMetres.distance(one.lat, one.lon, other.lat, other.lon, kx)
    }
}
