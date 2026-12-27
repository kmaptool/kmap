import Foundation

struct CellContours: BuildStep {
    /// Of the lines from the sweep to the file.
    private static let bytesPerCrossing = 64

    let context: BuildContext
    let store: ElevationStore
    /// Nil leaves the contours whole.
    let mask: GroundMask?
    let water: WaterBodies
    let folder: URL
    /// For the lines of the cells traced at once.
    let memory: MemoryBudget
    /// The cells with a tile that reads.
    let read = Counter()

    /// A tile that does not read costs its cell; a failed write fails the build.
    /// - Returns: the file, or nil for a cell without contours.
    func trace(_ cell: BBox, index: Int) async throws -> URL? {
        try Task.checkCancellation()
        let degree = DegreeCell(holding: cell.minLat, cell.minLon)
        guard let source = store.folder(of: degree) else { return nil }
        let tile = source.appendingPathComponent(degree.tileName)
        let name = String(format: "contour%04d", index)
        let started = ContourTiming.now()
        let grid: ContourGrid
        do {
            grid = try ContourTiming.measure("load") { try ContourGrid(contentsOf: tile) }
        } catch {
            try control.rethrowIfCancelled(error)
            log.warn("\(name): \(ErrorWords.of(error))")
            return nil
        }
        read.increment()
        // Ground the region only grazes is not traced.
        let tracer = ContourTracer(grid: grid, step: recipe.contourInterval, clip: cell)
        let crossings = ContourTiming.measure("count") { tracer.crossings() }
        guard crossings > 0 else { return nil }
        let file = folder.appendingPathComponent("\(name).osm.pbf")
        let counts = try await memory.holding(crossings * Self.bytesPerCrossing) {
            try Task.checkCancellation()
            let lines = lines(of: tracer, degree)
            if control.isCancelled { throw CancellationError() }
            return try write(lines, index: index, to: file)
        }
        guard let counts else { return nil }
        ContourTiming.cell(
            ContourCellTime(
                name: tile.lastPathComponent,
                start: started,
                seconds: ContourTiming.now() - started,
                points: counts.nodes
            )
        )
        log.append("\(name): \(counts.ways) contour(s), \(counts.nodes) node(s) from \(tile.lastPathComponent)")
        return file
    }

    /// Nil where there is nothing to write.
    private func write(_ lines: [ContourLine], index: Int, to file: URL) throws -> (nodes: Int, ways: Int)? {
        guard !lines.isEmpty else { return nil }
        return try ContourTiming.measure("write") {
            try ContourOutput.write(
                lines,
                to: file,
                nodeStart: ContourOutput.nodeIDBase + Int64(index) * ContourOutput.nodeIDSlice,
                wayStart: ContourOutput.wayIDBase + Int64(index) * ContourOutput.wayIDSlice,
                major: recipe.contourInterval * 10,
                medium: recipe.contourInterval * 5,
                shouldStop: control.stopAsked
            )
        }
    }

    /// Cut where they leave the region or meet water, the same for every cell, so that the seams
    /// stay in step.
    private func lines(of tracer: ContourTracer, _ degree: DegreeCell) -> [ContourLine] {
        let whole = tracer.trace()
        let onGround = ContourTiming.measure("mask") { mask.map { $0.clip(whole) } ?? whole }
        let onLand = ContourTiming.measure("water") {
            WaterMask(cellAt: degree.lat, degree.lon, water: water)?.clip(onGround) ?? onGround
        }
        // A line in pieces has no whole ring left to join.
        return ContourTiming.measure("split") { onLand.flatMap(\.ways) }
    }
}
