import Foundation

struct RepairDecision {
    let candidate: RepairCandidate
    let verdict: RepairVerdict

    /// The ids of the 2 ways, the metres between them and the verdict.
    func line(in network: RoadNetwork) -> String {
        let ways = [candidate.end.way, candidate.line.way].map { String(network.wayID[Int($0)]) }
        let metres = String(format: "%.3f", candidate.line.distance)
        return (ways + [metres, verdict.description]).joined(separator: " ")
    }
}
