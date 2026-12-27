import Foundation

/// Archives of ready `.hgt`, 1 degree at a time, tried at every source until 1 has it.
struct ViewfinderFetch: BuildStep {
    let context: BuildContext
    let relief: Relief
    let progress: ElevationProgress
    let first: ViewfinderDEM
    let others: [ViewfinderDEM]

    func run(_ step: FetchStep) async throws -> [UnreachedCells] {
        let cells = SourceCells(context: context, relief: relief).left(to: first, named: first.label)
        let missing = cells.filter { !first.has($0) }
        guard !missing.isEmpty else { return [] }
        let flight = Flight(), settled = Counter()
        let watch = FetchWatch(
            board: board,
            source: first.label,
            total: missing.count,
            flight: flight,
            report: step.report
        )
        var archives = try await ViewfinderArchives(context: context, sources: [first] + others, flight: flight)
        var have = cells.count - missing.count, arrivals = TileArrivals()
        try await watch.during({ settled.value }) {
            for cell in missing {
                let outcome = try await archives.fetch(cell, begins: progress.fetchStarted)
                if outcome.found {
                    have += 1
                } else if let trouble = outcome.trouble, trouble.isOfTheSource {
                    arrivals.unsettled.append(cell)
                    arrivals.trouble = arrivals.trouble ?? trouble
                } else if let trouble = outcome.trouble {
                    arrivals.refused.append(cell)
                    arrivals.refusal = arrivals.refusal ?? trouble
                } else {
                    arrivals.absent.append(cell)
                }
                settled.increment()
            }
        }
        log.ok(
            "Viewfinder: \(have)/\(cells.count) tile(s) in the cache"
                + (arrivals.absent.isEmpty ? "" : ", \(arrivals.absent.count) not published")
        )
        return arrivals.unreached(of: first.label)
    }
}
