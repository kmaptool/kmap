/// How far the first and the last samples of a raster are from the edges of a cell, inwards, in
/// units of the lattice. Less than 0 past the edge.
struct LatticeGaps {
    let west: Int
    let east: Int
    let north: Int
    let south: Int
    private let lattice: ArcLattice

    /// Of a raster of `columns` by `rows` samples, with its lattice turned to the cell.
    init(_ lattice: ArcLattice, columns: Int, rows: Int, in cell: DegreeCell) {
        let degree = ArcLattice.perDegree
        west = lattice.originLon - cell.lon * degree
        east = degree - west - (columns - 1) * lattice.stepLon
        north = (cell.lat + 1) * degree - lattice.originLat
        south = degree - north - (rows - 1) * lattice.stepLat
        self.lattice = lattice
    }

    /// As of every raster that covers the cell.
    var areWithinAStep: Bool {
        west <= lattice.stepLon && east <= lattice.stepLon && north <= lattice.stepLat && south <= lattice.stepLat
    }
}
