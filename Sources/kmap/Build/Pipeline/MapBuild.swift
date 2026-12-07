import Foundation

/// Cut finer for as long as a tile overflows.
struct MapBuild: BuildStep {
    private static let mostRounds = 8

    let context: BuildContext
    private let elevation: ElevationRun
    private let relief: Relief
    private let lists = DEMTileLists()

    init(_ context: BuildContext, elevation: ElevationRun) {
        self.context = context
        self.elevation = elevation
        relief = Relief(context.recipe)
    }

    /// The elevation runs beside the split: the first region waits for its contours, the road
    /// repair for its tiles.
    func run(_ cached: [URL]) async throws -> CompiledMap {
        let extracts = ExtractPins(workDirectory: workDirectory).pin(cached)
        let terrain = Gate<[URL]>()
        let stage = ElevationStage(context: context, relief: relief, lists: lists, terrain: terrain)
        let contours = elevation.start(stage, on: extracts)
        defer { contours.cancel() }

        let split = SplitStage(
            context: context,
            annotate: AnnotateStep(context: context, contours: contours, terrain: terrain)
        )
        var cut = TileCut(nodes: recipe.maxNodesPerTile)
        var annotated: [String]?
        var rounds = 0
        while true {
            let tiles = try await split.run(extracts, cut: cut, annotated: &annotated)
            try control.stopIfCancelled()
            do {
                return try await CompileStage(context: context, relief: relief).run(tiles)
            } catch BuildError.tileTooDense(let nodes, let failed) {
                board.set(.compile, .pending, "")
                rounds += 1
                guard rounds <= Self.mostRounds, let next = finer(cut, than: tiles, failed: failed) else {
                    throw BuildError.tileTooDense(nodes, failed: failed)
                }
                cut = next
            }
        }
    }

    /// Only the tiles mkgmap names are cut; where it names none, every tile is.
    private func finer(_ cut: TileCut, than tiles: TileSet, failed: [Int]) -> TileCut? {
        let indexes = Set(failed.map { $0 - recipe.mapIDBase }).filter { tiles.tiles.indices.contains($0) }
        guard indexes.isEmpty else {
            let next = cut.halving(indexes, of: tiles.tiles)
            if next != nil {
                log.warn(
                    "\(indexes.count) tile(s) held more detail than Garmin's"
                        + " 16 MB drawing section takes — cutting just those in half"
                )
            }
            return next
        }
        let next = cut.halvingAll()
        if let next {
            log.warn(
                "a tile held more detail than Garmin's 16 MB drawing section takes"
                    + " — re-splitting at \(next.nodes / 1000)k nodes per tile"
            )
        }
        return next
    }
}
