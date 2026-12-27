import Foundation

/// Converts cells of a mosaic into .hgt tiles.
struct HGTConversion {
    let mosaic: ElevationMosaic
    var grid = HGTGrid.oneArcSecond

    /// A cell without a height is an error, as is one whose own raster is absent or does not read:
    /// it would have only the edges of its neighbours.
    func draft(_ cell: DegreeCell) throws -> HGTDraft {
        guard let own = mosaic.tile(cell) else { throw mosaic.failure(cell) ?? HGTTrouble.noData(cell) }
        let nodes = MosaicNodes(mosaic, cell: cell)
        var rows = MosaicRows(mosaic, cell: cell, grid: grid)
        var draft = HGTDraft(grid, margin: margin(of: own, in: cell))
        var line = [Double](repeating: .nan, count: grid.side)
        try line.withUnsafeMutableBufferPointer { line in
            guard let heights = line.baseAddress else { return }
            for row in 0..<grid.side {
                if !rows.read(row, into: heights) {
                    for column in 0..<grid.side {
                        heights[column] = nodes.height(south: row * grid.step, east: column * grid.step) ?? .nan
                    }
                }
                if let failure = mosaic.failure(cell) { throw failure }
                draft.set(row: row, heights)
            }
        }
        guard draft.hasOwn else { throw HGTTrouble.noData(cell) }
        return draft
    }

    /// Returns how many nodes have a height.
    @discardableResult
    func write(_ cell: DegreeCell, to url: URL) throws -> Int {
        let draft = try draft(cell)
        try FileTools.write(Data(draft.tile.bytes), to: url)
        return draft.known
    }

    private func margin(of tile: MosaicTile, in cell: DegreeCell) -> HGTMargin {
        HGTMargin(LatticeGaps(tile.lattice, columns: tile.raster.width, rows: tile.raster.height, in: cell), grid)
    }
}
