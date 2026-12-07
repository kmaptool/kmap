import Foundation

/// As the cache stands before any source is asked.
struct FetchWeights {
    let relief: Relief
    let lists: DEMTileLists

    func of(_ steps: [ElevationFetchSource]) async -> [Double] {
        var weights: [Double] = []
        var claimed = Set<String>()
        for step in steps {
            guard let first = step.firstSource else {
                weights.append(0)
                continue
            }
            let cells = relief.store.sources.left(relief.ground.cells, to: first).filter {
                !claimed.contains(HGTName.of(lat: $0.lat, lon: $0.lon))
            }
            let (fetched, taken) = await share(of: step, in: cells)
            weights.append(Double(fetched))
            claimed.formUnion(taken.map { HGTName.of(lat: $0.lat, lon: $0.lon) })
        }
        return weights
    }

    /// - Returns: how many cells are downloaded, and those later sources need not bring.
    private func share(
        of step: ElevationFetchSource,
        in cells: [(lat: Int, lon: Int)]
    ) async -> (fetched: Int, taken: [(lat: Int, lon: Int)]) {
        switch step {
        case .direct(let source as any DEMTileSource):
            let share = await lists.share(source, of: cells)
            // A downloaded tile is converted, not fetched.
            let downloaded = share.unconverted.filter {
                FileTools.exists(source.downloadedTif(lat: $0.lat, lon: $0.lon))
            }
            return (share.asked.count, downloaded + share.asked)
        case .direct(let source as GEDTM30):
            return (cells.filter { !source.isDone(lat: $0.lat, lon: $0.lon) }.count, cells)
        case .direct:
            return (0, [])
        case .viewfinder(let resolutions):
            // No index is loaded yet: every cell not cached counts.
            let fetched = cells.filter {
                ViewfinderFetch.fetches(HGTName.of(lat: $0.lat, lon: $0.lon), resolutions: resolutions) { _ in true }
            }
            return (fetched.count, cells)
        }
    }
}
