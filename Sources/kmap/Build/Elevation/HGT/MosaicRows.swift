/// Whole rows of a cell. Every published source has a row of samples on each row of the output, so
/// only longitude is interpolated.
struct MosaicRows {
    let mosaic: ElevationMosaic
    let cell: DegreeCell
    let grid: HGTGrid
    private var plan: MosaicRowPlan?

    init(_ mosaic: ElevationMosaic, cell: DegreeCell, grid: HGTGrid) {
        self.mosaic = mosaic
        self.cell = cell
        self.grid = grid
    }

    /// False, with nothing written, where no raster has the row.
    mutating func read(_ row: Int, into out: UnsafeMutablePointer<Double>) -> Bool {
        let lat = (cell.lat + 1) * ArcLattice.perDegree - row * grid.step * ArcLattice.perArcSecond
        // The south edge is the first row of the cell below.
        let owner = row < grid.side - 1 ? cell : cell.offset(north: -1, east: 0)
        let found = mosaic.read(owner) { tile in
            tile.lattice.stepLat == grid.step * ArcLattice.perArcSecond
                ? try tile.row(at: lat).map { (tile.lattice, $0) } : nil
        }
        guard let (lattice, near) = found else { return false }
        let plan = plan(for: lattice)
        plan.interpolate(near, beyond(lattice, near.count, in: owner, at: lat), into: out)
        return true
    }

    /// The row of the raster to the east, empty where none goes on from this one.
    private func beyond(_ lattice: ArcLattice, _ columns: Int, in owner: DegreeCell, at lat: Int) -> [Float] {
        mosaic.read(owner.offset(north: 0, east: 1)) { tile in
            lattice.goes(on: tile.lattice, after: columns) ? try tile.row(at: lat) : nil
        } ?? []
    }

    private mutating func plan(for lattice: ArcLattice) -> MosaicRowPlan {
        if let plan, plan.originLon == lattice.originLon, plan.stepLon == lattice.stepLon { return plan }
        let made = MosaicRowPlan(lattice, cell: cell, grid: grid)
        plan = made
        return made
    }
}
