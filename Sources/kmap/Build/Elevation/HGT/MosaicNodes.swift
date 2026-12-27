/// Single nodes of a cell, bilinear between the samples around them.
struct MosaicNodes {
    let mosaic: ElevationMosaic
    let cell: DegreeCell
    private let sources: [DegreeCell]

    init(_ mosaic: ElevationMosaic, cell: DegreeCell) {
        self.mosaic = mosaic
        self.cell = cell
        sources = ElevationMosaic.sources(of: cell)
    }

    /// - Parameters:
    ///   - south: arc-seconds from the north edge.
    ///   - east: arc-seconds from the west edge.
    func height(south: Int, east: Int) -> Double? {
        let lat = (cell.lat + 1) * ArcLattice.perDegree - south * ArcLattice.perArcSecond
        let lon = cell.lon * ArcLattice.perDegree + east * ArcLattice.perArcSecond
        for source in sources {
            if let height = mosaic.read(source, { try height(lat, lon, in: $0) }) { return height }
        }
        return nil
    }

    private func height(_ lat: Int, _ lon: Int, in tile: MosaicTile) throws -> Double? {
        let lattice = tile.lattice
        // A raster across 180 deg is a whole turn away. One to the east ends long before the node.
        let east = ArcLattice.remainder(lon - lattice.originLon, ArcLattice.perTurn)
        let south = lattice.originLat - lat
        guard south >= 0 else { return nil }
        let column = east / lattice.stepLon, row = south / lattice.stepLat
        guard column < tile.raster.width, row < tile.raster.height else { return nil }
        let over = east % lattice.stepLon, down = south % lattice.stepLat

        guard let top = try height(tile, row: row, column: column, over: over) else { return nil }
        // Past the last row there is no sample.
        guard down > 0, let bottom = try height(tile, row: row + 1, column: column, over: over) else {
            return top
        }
        // Multiplied first: a half stays a half.
        return top + (bottom - top) * Double(down) / Double(lattice.stepLat)
    }

    /// Between 2 samples of a row.
    /// - Parameter over: units of the lattice from the sample to the west.
    private func height(
        _ tile: MosaicTile,
        row: Int,
        column: Int,
        over: Int
    ) throws -> Double? {
        guard let left = try sample(tile, row: row, column: column) else { return nil }
        guard over > 0 else { return left }
        guard let right = try sample(tile, row: row, column: column + 1) else { return nil }
        return left + (right - left) * Double(over) / Double(tile.lattice.stepLon)
    }

    /// Past the east edge, of the raster to the east.
    private func sample(_ tile: MosaicTile, row: Int, column: Int) throws -> Double? {
        if column < tile.raster.width { return try tile.height(row: row, column: column) }
        return mosaic.read(tile.cell.offset(north: 0, east: 1)) { next in
            tile.lattice.goes(on: next.lattice, after: tile.raster.width)
                ? try next.height(row: row, column: column - tile.raster.width) : nil
        }
    }
}
