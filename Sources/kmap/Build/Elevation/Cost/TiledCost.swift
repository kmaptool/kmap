import Foundation

/// Of a source with a file per cell. Its list has the cells.
struct TiledCost: SourceCosting {
    let source: any DEMTileSource
    let sizes: DownloadSizes
    let list: @Sendable () async -> Set<DegreeCell>?

    /// A file downloaded and not yet converted counts.
    func holds(_ cell: DegreeCell) -> Bool {
        source.has(cell) || FileTools.exists(source.downloadedTif(cell))
    }

    func cost(of cells: [DegreeCell]) async -> SourceCost {
        guard let list = await list() else {
            let files = cells.compactMap(source.tileURL)
            guard let size = await sizes.guess(for: files, isAbsent: { source.isAbsent($0) }) else {
                return .unmeasured(cells.count)
            }
            return SourceCost(
                published: cells.count,
                size: size,
                note: t("coverage list unavailable — a sampled guess")
            )
        }
        // From south to north: the tiles get thinner to the pole, and a sample has its share of
        // them.
        let published = cells.filter(list.contains).sorted { $0.lat < $1.lat }
        guard !published.isEmpty else { return .nothing(left: cells.count) }
        var cost = SourceCost.unmeasured(published.count)
        cost.claimed = Set(published)
        if let size = await sizes.total(of: published.compactMap(source.tileURL)) {
            cost.size = size
            cost.note = nil
        }
        return cost
    }
}
