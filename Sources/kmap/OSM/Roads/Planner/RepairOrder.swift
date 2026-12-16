import Foundation

/// The order in which the candidates are decided: as found, but of 2 ends that reach for the line of
/// each other, the one to be joined in its place goes first.
struct RepairOrder {
    let network: RoadNetwork

    /// Whether the end moves less onto a line than to the middle between it and the loose end of that
    /// line. Ends closer than `RepairPlanner.slip` are 1 place on the device.
    static func isJoinedInPlace(_ distance: Double, partnerAt apart: Double) -> Bool {
        apart > RepairPlanner.slip && distance < apart / 2
    }

    func sorted(_ candidates: [RoadRepair.Candidate]) -> [RoadRepair.Candidate] {
        var places: [Int: Int] = [:]
        for (at, candidate) in candidates.enumerated() { places[end(candidate.way, candidate.atEnd)] = at }
        var isTaken = [Bool](repeating: false, count: candidates.count)
        var sorted: [RoadRepair.Candidate] = []
        sorted.reserveCapacity(candidates.count)
        for (at, candidate) in candidates.enumerated() where !isTaken[at] {
            for other in [false, true].compactMap({ places[end(candidate.otherWay, $0)] })
            where !isTaken[other] && goesBefore(candidates[other], candidate) {
                isTaken[other] = true
                sorted.append(candidates[other])
            }
            isTaken[at] = true
            sorted.append(candidate)
        }
        return sorted
    }

    private func goesBefore(_ other: RoadRepair.Candidate, _ candidate: RoadRepair.Candidate) -> Bool {
        other.otherWay == candidate.way && other.distance < candidate.distance
            && Self.isJoinedInPlace(other.distance, partnerAt: apart(other, candidate))
    }

    private func apart(_ one: RoadRepair.Candidate, _ other: RoadRepair.Candidate) -> Double {
        let a = point(of: one), b = point(of: other)
        let east = (network.lon[a] - network.lon[b]) * RoadRepair.metresPerLonDegree(at: network.lat[a])
        let north = (network.lat[a] - network.lat[b]) * RoadRepair.metresPerDegree
        return (east * east + north * north).squareRoot()
    }

    private func point(of candidate: RoadRepair.Candidate) -> Int {
        let points = network.points(of: Int(candidate.way))
        return candidate.atEnd ? points.upperBound - 1 : points.lowerBound
    }

    private func end(_ way: Int32, _ atEnd: Bool) -> Int {
        Int(way) * RoadRepair.endsPerWay + (atEnd ? 1 : 0)
    }
}
