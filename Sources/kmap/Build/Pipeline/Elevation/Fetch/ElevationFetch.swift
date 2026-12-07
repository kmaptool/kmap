import Foundation

struct ElevationFetch: BuildStep {
    static let lanes = max(2, min(6, Machine.workers))

    let context: BuildContext
    let relief: Relief
    let progress: ElevationProgress
    let lists: DEMTileLists

    func run() async throws {
        let steps = relief.store.sources.steps
        let course = ProgressCourse(weights: await FetchWeights(relief: relief, lists: lists).of(steps))
        for (index, step) in steps.enumerated() {
            let last = index == steps.count - 1
            let report = board.report(.elevation).part(index, of: course)
            switch step {
            case .direct(let source):
                if let tiled = source as? any DEMTileSource {
                    try await fetch(tiled, last: last, report: report)
                } else if let gedtm = source as? GEDTM30 {
                    try await GEDTMFetch(context: context, relief: relief, progress: progress, source: gedtm)
                        .run(last: last, report: report)
                }
            case .viewfinder(let resolutions):
                try await ViewfinderFetch(
                    context: context,
                    relief: relief,
                    progress: progress,
                    resolutions: resolutions
                )
                .run(last: last, report: report)
            }
        }
    }

    private func fetch(_ source: some DEMTileSource, last: Bool, report: ProgressReport) async throws {
        try await TiledDEMFetch(context: context, relief: relief, progress: progress, lists: lists, source: source)
            .run(last: last, report: report)
    }
}
