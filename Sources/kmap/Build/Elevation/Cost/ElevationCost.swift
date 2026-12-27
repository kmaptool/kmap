import Foundation

/// What the elevation for a map will cost to download. The cells are those of the build, and as in
/// the build each source is only for the cells that the ones before it lack.
struct ElevationCost: Sendable {
    var sizes = DownloadSizes()
    var tileList: @Sendable (any DEMTileSource) async -> Set<DegreeCell>? = { await DEMTileList(source: $0).cells() }
    var viewfinderIndex: @Sendable (ViewfinderDEM) async -> ViewfinderIndex? = { source in
        try? await ViewfinderIndex.open(for: source, server: ServerRecord()) { _ in }
    }

    /// 1 per source, in the order of the list. None for an id of no source: a build refuses it.
    func estimate(_ sources: DEMSourceList, cells: [DegreeCell]) async -> [ElevationEstimate] {
        guard !cells.isEmpty else { return [] }
        var estimates: [ElevationEstimate] = []
        var covered = Set<DegreeCell>(), held = Set<DegreeCell>()
        for id in sources.ids {
            guard let source = DEMSources.named(id) else { continue }
            let costing = costing(source)
            let cached = cells.filter(costing.holds)
            held.formUnion(cached)
            covered.formUnion(cached)
            let wanted = cells.filter { !covered.contains($0) && !costing.hasNothing(for: $0) }
            let cost = wanted.isEmpty ? .nothing : await costing.cost(of: wanted)
            covered.formUnion(cost.claimed)
            estimates.append(
                ElevationEstimate(
                    source: id,
                    cells: cells.count,
                    cached: cached.count,
                    held: held.count,
                    wanted: wanted.count,
                    published: cost.published,
                    bytes: cost.size?.bytes,
                    exact: cost.size?.isExact ?? false,
                    sampled: cost.size?.asked ?? 0,
                    archives: cost.archives,
                    note: cost.note
                )
            )
        }
        return estimates
    }

    private func costing(_ source: any DEMSource) -> any SourceCosting {
        switch source.kind {
        case .tiled(let source): TiledCost(source: source, sizes: sizes, list: { await tileList(source) })
        case .gedtm(let source): GEDTM30Cost(source: source)
        case .viewfinder(let source):
            ViewfinderCost(source: source, sizes: sizes, index: { await viewfinderIndex(source) })
        }
    }
}
