/// The raster of a cell, open for sampling.
final class MosaicTile {
    let raster: GeoTIFF
    let cell: DegreeCell
    /// Turned to the cell.
    let lattice: ArcLattice

    init(_ raster: GeoTIFF, of cell: DegreeCell) throws {
        guard let lattice = ArcLattice(raster.placement)?.turned(to: cell) else {
            throw GeoTIFFTrouble.unsupported("samples not on a 0.001 arc-second grid")
        }
        guard LatticeGaps(lattice, columns: raster.width, rows: raster.height, in: cell).areWithinAStep else {
            throw GeoTIFFTrouble.elsewhere(cell)
        }
        self.raster = raster
        self.cell = cell
        self.lattice = lattice
    }

    /// The row on this latitude, in units of the lattice; nil if none is.
    func row(at lat: Int) throws -> [Float]? {
        let south = lattice.originLat - lat
        guard south >= 0, south % lattice.stepLat == 0, south / lattice.stepLat < raster.height else { return nil }
        return try raster.row(south / lattice.stepLat)
    }

    func height(row: Int, column: Int) throws -> Double? {
        try raster.value(row: row, column: column).map(Double.init)
    }
}
