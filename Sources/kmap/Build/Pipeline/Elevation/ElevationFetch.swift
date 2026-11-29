import Foundation

/// The fetch dispatcher: fills the `.hgt` cache from every source the recipe
/// names, in the order it names them.

extension BuildPipeline {
    /// 1 fetch in the recipe's order: a direct source, or a run of Viewfinder resolutions
    /// (chained per cell).
    enum FetchStep {
        case direct(any DEMSource)
        case viewfinder([Int])
    }

    /// The recipe's sources as fetches, in its order, so each fills only the gaps of
    /// those before it.
    var fetchSteps: [FetchStep] {
        var steps: [FetchStep] = []
        for id in demSourceList {
            if let source = DEMSources.named(id) {
                steps.append(.direct(source))
            } else if id.hasPrefix("view"), let resolution = Int(id.dropFirst(4)), resolution == 1 || resolution == 3 {
                if case .viewfinder(let run)? = steps.last {
                    steps[steps.count - 1] = .viewfinder(run + [resolution])
                } else {
                    steps.append(.viewfinder([resolution]))
                }
            }
        }
        return steps
    }

    /// Fills the `.hgt` cache from every source the recipe names, in its order.
    func fetchElevationTiles(covering bbox: BBox) async throws {
        let steps = fetchSteps
        let course = ProgressCourse(weights: await fetchWeights(steps))
        for (index, step) in steps.enumerated() {
            let last = index == steps.count - 1
            let progress = report(.elevation).part(index, of: course)
            switch step {
            case .direct(let source):
                if let tiled = source as? any DEMTileSource {
                    try await fetchDEMTiles(tiled, covering: bbox, last: last, progress: progress)
                } else if let gedtm = source as? GEDTM30 {
                    try await fetchGEDTMTiles(gedtm, covering: bbox, last: last, progress: progress)
                }
            case .viewfinder(let resolutions):
                try await fetchViewfinderTiles(resolutions, covering: bbox, last: last, progress: progress)
            }
        }
    }
}
