import Foundation

/// Archives of ready `.hgt`, 1 degree at a time, tried at every resolution until 1 answers; a cell
/// none has is open sea.
struct ViewfinderFetch: BuildStep {
    let context: BuildContext
    let relief: Relief
    let progress: ElevationProgress
    let resolutions: [Int]

    static func fetches(_ cell: String, resolutions: [Int], indexed: (Int) -> Bool) -> Bool {
        for resolution in resolutions {
            if ViewfinderDEM.isComplete(ViewfinderDEM.cachedTile(cell, resolution: resolution), resolution: resolution)
            {
                return false
            }
            if indexed(resolution) { return true }
        }
        return false
    }

    func run(last: Bool, report: ProgressReport) async throws {
        guard let first = resolutions.first else { return }
        let cells = SourceCells(context: context, relief: relief)
            .left(to: ViewfinderDEM.sourceID(first), named: "Viewfinder")
            .map { HGTName.of(lat: $0.lat, lon: $0.lon) }
        guard !cells.isEmpty else {
            if last { progress.downloadsFinished() }
            return
        }
        var archives = try await ViewfinderArchives(context: context, resolutions: resolutions)
        let toFetch = cells.filter { cell in
            Self.fetches(cell, resolutions: resolutions) { archives.indexes[$0] != nil }
        }
        .count
        var tried = 0, have = 0, sea = 0
        // An archive should have held them: a failure, not sea.
        var unreached: [String] = []
        var trouble: Error?
        for (position, cell) in cells.enumerated() {
            let outcome = try await archives.fetch(cell, begins: progress.fetchStarted)
            if outcome.found {
                have += 1
            } else if let failure = outcome.trouble {
                unreached.append(cell)
                trouble = failure
            } else {
                sea += 1
            }
            if outcome.tried { tried += 1 }
            board.detail(.elevation, "Viewfinder \(position + 1)/\(cells.count) · \(cell)")
            if toFetch > 0 { report(Double(tried) / Double(toFetch)) }
        }
        if last { progress.downloadsFinished() }
        log.ok(
            "Viewfinder: \(have)/\(cells.count) tile(s) in the cache"
                + (sea == 0 ? "" : ", \(sea) not published (open sea)")
        )
        guard let trouble else { return }
        // With none at all the build would end with no relief and succeed.
        if have == 0 { throw trouble }
        log.warn(
            "Viewfinder: \(unreached.count) tile(s) could not be had (\(unreached.joined(separator: ", ")))"
                + " — their ground has no relief this time"
        )
    }
}
