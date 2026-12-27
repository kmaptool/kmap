/// The rasters that no cell needs any more.
struct MosaicLoans {
    /// Nil where they are not known: then a cell with a raster is one.
    let converting: Set<DegreeCell>?
    private var released: Set<DegreeCell> = []

    init(converting: Set<DegreeCell>?) {
        self.converting = converting
    }

    /// The cell is converted. A raster that only lends its edges is done after its last borrower.
    /// - Parameter hasRaster: used where the cells to be converted are not known.
    /// - Returns: the cell itself, and the neighbours done with it.
    mutating func release(_ cell: DegreeCell, hasRaster: (DegreeCell) -> Bool) -> [DegreeCell] {
        released.insert(cell)
        return ElevationMosaic.sources(of: cell).filter { $0 == cell || isDone($0, hasRaster) }
    }

    private func isDone(_ lender: DegreeCell, _ hasRaster: (DegreeCell) -> Bool) -> Bool {
        let isLentOnly = converting.map { !$0.contains(lender) } ?? false
        guard released.contains(lender) || isLentOnly else { return false }
        return !ElevationMosaic.sources(of: lender).contains { borrower in
            !released.contains(borrower) && (converting?.contains(borrower) ?? hasRaster(borrower))
        }
    }
}
