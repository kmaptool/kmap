import Foundation

/// The order in which the candidates are decided: as found, but of the 2 ends of a road the one
/// with the shorter gap goes first, and of 2 ends that reach for the line of each other the one to
/// be joined in its place. A road goes before the platform or the pier beside the same end, and the
/// nearest line before the others.
struct RepairOrder {
    let network: RoadNetwork

    /// Whether the end moves less onto a line than to the middle between it and the loose end of
    /// that line. Ends closer than `RepairGap.slip` are 1 place on the device.
    static func isJoinedInPlace(_ distance: Double, partnerAt apart: Double) -> Bool {
        apart > RepairGap.slip && distance < apart / 2
    }

    /// - Parameter candidates: for each end the nearest road is the first one.
    func sorted(_ candidates: [RepairCandidate]) -> [RepairCandidate] {
        var known = Set<RoadEnd>(), nearest: [RepairCandidate] = [], others: [RepairCandidate] = []
        for candidate in candidates where candidate.line.way < network.roadCount {
            if known.insert(candidate.end).inserted { nearest.append(candidate) } else { others.append(candidate) }
        }
        return sortedByGap(nearest) + others + candidates.filter { $0.line.way >= network.roadCount }
    }

    /// Each end is 1 candidate at most.
    private func sortedByGap(_ candidates: [RepairCandidate]) -> [RepairCandidate] {
        var places: [RoadEnd: Int] = [:]
        for (at, candidate) in candidates.enumerated() {
            places[candidate.end] = at
        }
        var isTaken = [Bool](repeating: false, count: candidates.count)
        var sorted: [RepairCandidate] = []
        sorted.reserveCapacity(candidates.count)
        for (at, candidate) in candidates.enumerated() where !isTaken[at] {
            let own = RoadEnd(way: candidate.end.way, atEnd: !candidate.end.atEnd)
            let others = [own] + [false, true].map { RoadEnd(way: candidate.line.way, atEnd: $0) }
            for other in others.compactMap({ places[$0] })
            where !isTaken[other] && goesBefore(candidates[other], candidate) {
                isTaken[other] = true
                sorted.append(candidates[other])
            }
            isTaken[at] = true
            sorted.append(candidate)
        }
        return sorted
    }

    private func goesBefore(_ other: RepairCandidate, _ candidate: RepairCandidate) -> Bool {
        guard other.line.distance < candidate.line.distance else { return false }
        if other.end.way == candidate.end.way { return true }
        return other.line.way == candidate.end.way
            && Self.isJoinedInPlace(other.line.distance, partnerAt: apart(other.end, candidate.end))
    }

    private func apart(_ one: RoadEnd, _ other: RoadEnd) -> Double {
        let a = network.point(of: one), b = network.point(of: other)
        let lat = network.lat[a], kx = GroundMetres.perLonDegree(at: lat)
        return GroundMetres.distance(lat, network.lon[a], network.lat[b], network.lon[b], kx)
    }
}
