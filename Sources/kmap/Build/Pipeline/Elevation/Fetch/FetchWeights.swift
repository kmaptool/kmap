import Foundation

/// By what is in the cache before the fetch.
struct FetchWeights {
    let relief: Relief
    let lists: DEMTileLists

    func of(_ steps: [ElevationFetchSource]) async -> [FetchWork] {
        var work: [FetchWork] = []
        var claimed = Set<DegreeCell>()
        for step in steps {
            let cells = relief.store.sources.left(relief.ground.cells, to: step.first).filter { !claimed.contains($0) }
            let share = await share(of: step, in: cells)
            work.append(share.work)
            claimed.formUnion(share.taken)
        }
        return work
    }

    /// - Returns: the work, and the cells later sources need not bring.
    private func share(
        of step: ElevationFetchSource,
        in cells: [DegreeCell]
    ) async -> (work: FetchWork, taken: [DegreeCell]) {
        switch step {
        case .tiled(let source):
            let share = await lists.share(source, of: cells)
            // A downloaded tile is converted, not fetched.
            let downloaded = share.unconverted.filter { FileTools.exists(source.downloadedTif($0)) }
            let taken = downloaded + share.asked
            return (FetchWork(downloads: share.asked.count, conversions: taken.count), taken)
        case .gedtm(let source):
            let left = cells.filter { !source.isDone($0) }.count
            return (FetchWork(downloads: left, conversions: left), cells.filter { !source.marks.has($0) })
        case .viewfinder(let first, _):
            // No index is loaded yet: every cell not cached counts.
            return (FetchWork(downloads: cells.filter { !first.has($0) }.count, conversions: 0), cells)
        }
    }
}
