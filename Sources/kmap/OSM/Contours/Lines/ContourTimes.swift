import Foundation

/// The seconds of the phases, and of the cells, for how the lanes were filled.
struct ContourTimes {
    /// So that an empty stage has zeros and not nan.
    private static let leastSeconds = 0.001

    let origin = DispatchTime.now().uptimeNanoseconds
    var cells: [ContourCellTime] = []
    /// In the order of the first call.
    private var phases: [(name: String, seconds: Double)] = []

    private var work: Double { phases.reduce(0) { $0 + $1.seconds } }

    private var slowest: String {
        "  slowest cells: "
            + cells.sorted { $0.seconds > $1.seconds }.prefix(5)
            .map { String(format: "%@ %.1f s (starts at %.1f)", $0.name, $0.seconds, $0.start) }
            .joined(separator: ", ")
    }

    private var points: String {
        let points = cells.reduce(0) { $0 + $1.points }
        return String(format: "  %d points, %.2f us of work each", points, work * 1e6 / Double(max(points, 1)))
    }

    mutating func add(_ phase: String, _ seconds: Double) {
        if let at = phases.firstIndex(where: { $0.name == phase }) {
            phases[at].seconds += seconds
        } else {
            phases.append((phase, seconds))
        }
    }

    func lines(wall: Double, lanes: Int) -> [String] {
        guard !cells.isEmpty else { return [] }
        return [total(wall: wall, lanes: lanes)] + phaseLines(wall: wall, lanes: lanes)
            + [occupancy(lanes: lanes), slowest, points]
    }

    private func total(wall: Double, lanes: Int) -> String {
        String(
            format: "contour timing: %.1f s wall, %.1f s of work in %d lanes, %.1f cores busy",
            wall,
            work,
            lanes,
            work / max(wall, Self.leastSeconds)
        )
    }

    private func phaseLines(wall: Double, lanes: Int) -> [String] {
        phases.map {
            String(
                format: "  %-10@ %7.1f s  %5.1f%% of work  %5.1f%% of wall",
                $0.name as NSString,
                $0.seconds,
                100 * $0.seconds / max(work, Self.leastSeconds),
                100 * $0.seconds / max(wall, Self.leastSeconds) / Double(lanes)
            )
        }
    }

    /// A long cell at the end leaves the other lanes idle.
    private func occupancy(lanes: Int) -> String {
        var events = cells.flatMap { [(at: $0.start, change: 1), (at: $0.end, change: -1)] }
        events.sort { $0.at < $1.at }
        var running = 0
        var previous = 0.0, laneSeconds = 0.0, sparse = 0.0
        for event in events {
            let passed = event.at - previous
            laneSeconds += Double(running) * passed
            if running > 0, running < max(1, lanes / 2) { sparse += passed }
            running += event.change
            previous = event.at
        }
        let last = max(previous, Self.leastSeconds)
        return String(
            format: "  %d cells; mean occupancy %.1f lanes; %.1f s (%.0f%%) below half the lanes",
            cells.count,
            laneSeconds / last,
            sparse,
            100 * sparse / last
        )
    }
}
