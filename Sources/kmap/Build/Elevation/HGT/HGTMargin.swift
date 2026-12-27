/// The lines of nodes at the edges of a cell that its own raster does not reach. A raster of a cell
/// ends no more than a step of its own from each edge.
struct HGTMargin: Equatable {
    let west: Int
    let east: Int
    let north: Int
    let south: Int

    init(west: Int, east: Int, north: Int, south: Int) {
        self.west = west
        self.east = east
        self.north = north
        self.south = south
    }

    /// Of a raster that covers the cell.
    init(_ gaps: LatticeGaps, _ grid: HGTGrid) {
        self.init(
            west: Self.lines(in: gaps.west, grid),
            east: Self.lines(in: gaps.east, grid),
            north: Self.lines(in: gaps.north, grid),
            south: Self.lines(in: gaps.south, grid)
        )
    }

    func lines(at edge: HGTEdge) -> Int {
        switch edge {
        case .east: east
        case .west: west
        case .south: south
        case .north: north
        }
    }

    /// Whether the raster has samples on both sides of a row, or in it.
    func reaches(row: Int, of grid: HGTGrid) -> Bool { row >= north && row < grid.side - south }

    /// The same of the columns. None for a raster that lies between 2 of them.
    func columns(of grid: HGTGrid) -> Range<Int> { west..<max(west, grid.side - east) }

    /// The nodes from an edge to the first sample.
    private static func lines(in gap: Int, _ grid: HGTGrid) -> Int {
        let node = grid.step * ArcLattice.perArcSecond
        return gap > 0 ? (gap + node - 1) / node : 0
    }
}
