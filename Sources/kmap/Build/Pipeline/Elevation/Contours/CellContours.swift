import Foundation

struct CellContours: BuildStep {
    let context: BuildContext
    let store: ElevationStore
    /// Nil leaves the contours whole.
    let mask: GroundMask?
    let water: WaterBodies
    let folder: URL

    /// A tile that does not read costs its cell; a failed write fails the build.
    func trace(_ cell: BBox, index: Int) throws {
        try Task.checkCancellation()
        let degree = (lat: Int(cell.minLat.rounded(.down)), lon: Int(cell.minLon.rounded(.down)))
        guard let source = store.folder(of: degree) else { return }
        let tile = source.appendingPathComponent(HGTName.of(lat: degree.lat, lon: degree.lon) + ".hgt")
        let name = String(format: "contour%04d", index)
        let started = ContourTiming.now()
        let grid: Contours.Grid
        do {
            grid = try ContourTiming.measure("load") { try Contours.Grid(contentsOf: tile) }
        } catch {
            try control.rethrowIfCancelled(error)
            log.warn("\(name): \(ErrorWords.of(error))")
            return
        }
        let lines = lines(of: grid, in: cell, degree)
        guard !lines.isEmpty else { return }
        let counts = try ContourTiming.measure("write") {
            try ContourOutput.write(
                lines,
                to: folder.appendingPathComponent("\(name).osm.pbf"),
                nodeStart: ContourOutput.nodeIDBase + Int64(index) * ContourOutput.nodeIDSlice,
                wayStart: ContourOutput.wayIDBase + Int64(index) * ContourOutput.wayIDSlice,
                major: recipe.contourInterval * 10,
                medium: recipe.contourInterval * 5
            )
        }
        ContourTiming.cell(
            index: index,
            name: tile.lastPathComponent,
            start: started,
            seconds: ContourTiming.now() - started,
            points: counts.nodes
        )
        log.append("\(name): \(counts.ways) contour(s), \(counts.nodes) node(s) from \(tile.lastPathComponent)")
    }

    /// Cut where they leave the region or meet water, alike in whichever cell asks, so the seams
    /// stay in step.
    private func lines(of grid: Contours.Grid, in cell: BBox, _ degree: (lat: Int, lon: Int)) -> [Contours.Line] {
        var tracer = Contours(grid: grid, step: recipe.contourInterval)
        // Ground the region only grazes is not traced.
        tracer.clip = (minLat: cell.minLat, minLon: cell.minLon, maxLat: cell.maxLat, maxLon: cell.maxLon)
        let raw = tracer.trace()
        let whole = ContourTiming.measure("split") { Contours.split(raw) }
        let onGround = ContourTiming.measure("mask") { mask.map { $0.clip(whole) } ?? whole }
        return ContourTiming.measure("water") {
            WaterMask(cellAt: degree.lat, degree.lon, water: water)?.clip(onGround) ?? onGround
        }
    }
}
