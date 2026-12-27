import Foundation

/// Reads the roads of an extract and plans their repair.
struct RepairScan {
    private enum Step: Hashable, Sendable {
        case load, find, plan
    }

    /// Of the whole scan on Germany.
    static let seconds = 47.1
    private static let course = ProgressCourse<Step>([(.load, 28.8), (.find, 6.8), (.plan, 11.5)])

    let url: URL
    let options: RepairScanOptions
    let timings: ScanTimings
    let idleness: Idleness
    var shouldStop: @Sendable () -> Bool = { false }
    var progress = ProgressReport.silent

    func run() throws -> RepairScanResult {
        let network = try timings.timed("  read the road network") {
            try RoadNetworkLoader(
                url: url,
                shouldStop: shouldStop,
                progress: progress.part(.load, of: Self.course),
                inventedIDs: options.inventedIDs
            )
            .load()
        }
        try checkStop()
        let (found, loose) = timings.timed("  found the loose ends") {
            LooseEndSearch(
                network: network,
                limit: options.radius,
                outline: options.outline,
                progress: progress.part(.find, of: Self.course)
            )
            .candidates()
        }
        try checkStop()
        let onePlace = timings.timed("  found the places without a common node") {
            OnePlaceSearch(
                network: network,
                loose: loose,
                limit: options.radius,
                outline: options.outline,
                shouldStop: shouldStop
            ).find()
        }
        try checkStop()
        let terrain = timings.timed("  waited for the elevation") {
            options.terrain.terrain(idleness: idleness)
        }
        try checkStop()
        let started = Date()
        var waited = 0.0
        let plan = RepairPlanner(
            network: network,
            terrain: terrain,
            bridging: options.bridgesObstacles,
            limit: options.radius,
            earlier: {
                guard let earlier = options.earlier else { return RegionRepairs() }
                let asked = Date()
                defer { waited = Date().timeIntervalSince(asked) }
                return earlier.wait()
            },
            shouldStop: shouldStop,
            inventedIDBase: network.freeID,
            progress: progress.part(.plan, of: Self.course),
            onePlace: onePlace
        )
        .plan(found, loose: loose)
        if options.earlier != nil { timings.note("  wait for the previous region", seconds: waited) }
        timings.note("  planned the repairs", seconds: Date().timeIntervalSince(started) - waited)
        try checkStop()
        progress(1)
        return RepairScanResult(plan: plan, judged: judged(in: network, found: found))
    }

    /// The ends near a line, whatever became of them, and those that go no further. A loose end
    /// that no line is near may have one in another extract. None without an outline: the roads at
    /// an end may not all be in the extract.
    private func judged(in network: RoadNetwork, found: [RepairCandidate]) -> [Int64] {
        guard options.hasNext, options.outline != nil else { return [] }
        return IDSort.unique(of: [found.map { network.refs[network.point(of: $0.end)] }, Array(network.noExit)])
    }

    private func checkStop() throws {
        if shouldStop() { throw CancellationError() }
    }
}
