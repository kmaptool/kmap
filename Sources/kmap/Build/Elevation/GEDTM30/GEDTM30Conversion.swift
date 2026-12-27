import Foundation

/// Writes cells of the raster as .hgt tiles.
struct GEDTM30Conversion {
    let layout: GEDTM30Layout
    private let grid = HGTGrid.oneArcSecond

    /// The samples of a tile from its bytes in the file.
    func samples(_ stored: Data) throws -> [Float] {
        var raw: [UInt8]
        do {
            raw = try [UInt8](unsafeUninitializedCapacity: layout.tile.bytes) { out, filled in
                try stored.withUnsafeBytes { try Deflate.inflate($0, into: out, expecting: layout.tile.bytes) }
                filled = layout.tile.bytes
            }
        } catch {
            throw GEDTM30Trouble.truncated
        }
        return layout.tile.floats(from: &raw)
    }

    /// Returns how many nodes have a height. With none, open sea, nothing is written.
    /// - Parameter samples: those of a tile, nil where it is all nodata.
    func write(_ cell: DegreeCell, to url: URL, samples: (Int) throws -> [Float]?) throws -> Int {
        let corner = try layout.corner(of: cell)
        var out = [UInt8](repeating: 0, count: grid.bytes)
        var ground = 0
        for tile in try layout.tiles(under: cell) {
            guard let samples = try samples(tile) else { continue }
            ground += place(samples, of: tile, corner, into: &out)
        }
        guard ground > 0 else { return 0 }
        try FileTools.write(Data(out), to: url, through: ElevationPart(of: url).url)
        return ground
    }

    /// The part of the cell that is on the tile.
    private func place(
        _ samples: [Float],
        of tile: Int,
        _ corner: (row: Int, column: Int),
        into out: inout [UInt8]
    ) -> Int {
        let top = tile / layout.tilesAcross * layout.tile.height - corner.row
        let left = tile % layout.tilesAcross * layout.tile.width - corner.column
        let rows = (top..<top + layout.tile.height).clamped(to: 0..<grid.side)
        let columns = (left..<left + layout.tile.width).clamped(to: 0..<grid.side)
        var ground = 0
        samples.withUnsafeBufferPointer { samples in
            out.withUnsafeMutableBufferPointer { out in
                guard let from = samples.baseAddress, let to = out.baseAddress else { return }
                for row in rows {
                    ground += HGTHeights.store(
                        from + (row - top) * layout.tile.width + (columns.lowerBound - left),
                        count: columns.count,
                        nodata: layout.nodata,
                        into: to + (row * grid.side + columns.lowerBound) * 2
                    )
                }
            }
        }
        return ground
    }
}
