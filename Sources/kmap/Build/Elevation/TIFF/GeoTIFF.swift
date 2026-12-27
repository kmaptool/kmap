import Foundation

/// An elevation raster read without GDAL: classic TIFF of 1 band, tiled or in strips, uncompressed,
/// LZW, PackBits or DEFLATE. Tiles are decoded on demand and kept.
struct GeoTIFF {
    let placement: GeoTIFFPlacement
    private let tiles: GeoTIFFTiles
    private let decoded = Locked<[Int: [Float]]>([:])

    init(contentsOf url: URL) throws {
        let data = try Data(contentsOf: url, options: .alwaysMapped)
        guard data.count > 8, let order = TIFFOrder(opening: data) else { throw GeoTIFFTrouble.notTIFF }
        switch TIFFVersion(rawValue: order.int(data, 2, 2)) {
        case .classic: break
        case .big: throw GeoTIFFTrouble.bigTIFF
        case nil: throw GeoTIFFTrouble.notTIFF
        }
        let tags = try GeoTIFFTags(data, order: order)
        let layout = try GeoTIFFLayout(tags, bigEndian: order.bigEndian, fileSize: data.count)
        tiles = GeoTIFFTiles(data: data, layout: layout)
        placement = try GeoTIFFPlacement(tags)
    }

    var width: Int { tiles.layout.width }
    var height: Int { tiles.layout.height }

    /// Nil outside the raster.
    func value(row: Int, column: Int) throws -> Float? {
        guard row >= 0, row < height, column >= 0, column < width else { return nil }
        let block = tiles.layout.block
        let samples = try samples(of: row / block.height * tiles.layout.tilesAcross + column / block.width)
        return samples[row % block.height * block.width + column % block.width]
    }

    /// From west to east; empty outside the raster.
    func row(_ row: Int) throws -> [Float] {
        guard row >= 0, row < height else { return [] }
        let block = tiles.layout.block, across = tiles.layout.tilesAcross
        var out: [Float] = []
        out.reserveCapacity(width)
        let from = row % block.height * block.width
        for column in 0..<across {
            let samples = try samples(of: row / block.height * across + column)
            out += samples[from..<(from + min(block.width, width - out.count))]
        }
        return out
    }

    /// A tile needed later is decoded again.
    func dropDecoded() {
        decoded.withLock { $0.removeAll() }
    }

    private func samples(of tile: Int) throws -> [Float] {
        if let kept = decoded.withLock({ $0[tile] }) { return kept }
        let samples = try read(tile)
        decoded.withLock { $0[tile] = samples }
        return samples
    }

    private func read(_ tile: Int) throws -> [Float] {
        let block = tiles.layout.block
        if tiles.layout.isLeftOut(tile) { return block.missing }
        var raw = try tiles.bytes(of: tile)
        return block.heights(from: &raw)
    }
}
