import Foundation

struct ElevationStage: BuildStep {
    let context: BuildContext
    let relief: Relief
    let lists: DEMTileLists
    /// Opens with the folders the DEM layer reads, once their tiles are on disk.
    let terrain: Gate<[URL]>

    func run(_ extracts: [URL]) async throws -> [URL] {
        // However it ends: the repair waits for what the cache holds.
        defer { terrain.open(relief.store.searchPaths()) }
        guard recipe.needsElevationData else {
            board.set(.elevation, .skipped, t("not requested"))
            board.set(.elevationBuild, .skipped, t("not requested"))
            return []
        }
        board.set(.elevation, .running, t("preparing"))
        SummitHeights(context: context, relief: relief).clear()
        Paths.ensure(Paths.hgtCache)
        guard recipe.coverage.isValid else { throw BuildError.noBoundingBox(recipe.mapName) }
        await relief.ground.trim(log: log) { [control] in control.isCancelled }
        log.step("elevation data for \(max(1, relief.ground.cells.count)) × 1° tile(s) from \(recipe.demSources)")

        let progress = ElevationProgress(
            context: context,
            relief: relief,
            extractBytes: extracts.reduce(Int64(0)) { $0 + FileTools.size(of: $1) }
        )
        try await timings.measure(.elevation, "fetch the tiles") {
            try await ElevationFetch(context: context, relief: relief, progress: progress, lists: lists).run()
        }
        // For a source that returned before saying so.
        progress.downloadsFinished()
        progress.buildStarted(t("preparing"))
        relief.store.forget()
        terrain.open(relief.store.searchPaths())

        let contours =
            recipe.contours
            ? try await ContourTracing(context: context, relief: relief, progress: progress).run(extracts) : []
        let tiles = recipe.demLayer ? relief.store.count() : 0
        if recipe.demLayer {
            guard tiles > 0 else { throw BuildError.noElevationTiles }
            log.ok("\(tiles) elevation tile(s) cached for the DEM layer")
        }
        // After the tracing, as a raised cell would change the contours.
        board.advance(.elevationBuild, fraction: progress.course.position(.summits))
        await timings.measure(.elevationBuild, "burn the summits in") {
            SummitHeights(context: context, relief: relief).burn(extracts)
        }
        guard !recipe.contours else {
            board.set(.elevationBuild, .done, tn("%d contour file(s)", contours.count))
            return contours
        }
        let worked = progress.hasConverted || recipe.fixSummits
        board.set(.elevationBuild, worked ? .done : .skipped, tn("%d elevation tile(s)", tiles))
        return []
    }
}
