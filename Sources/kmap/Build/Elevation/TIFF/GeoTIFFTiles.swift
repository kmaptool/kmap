import Foundation

/// The tiles of a file as decompressed bytes.
struct GeoTIFFTiles {
    let data: Data
    let layout: GeoTIFFLayout

    /// As many bytes as a whole tile has, 0 past the end of a short last strip.
    func bytes(of tile: Int) throws -> [UInt8] {
        let stored = layout.tiles[tile], whole = layout.block.bytes, least = layout.leastBytes(of: tile)
        switch layout.compression {
        case .none:
            return try data.withUnsafeBytes { try padded(UnsafeRawBufferPointer(rebasing: $0[stored]), least: least) }
        case .lzw:
            let out = TIFFLZW.decode(data.subdata(in: stored), expecting: whole)
            return try out.withUnsafeBytes { try padded($0, least: least) }
        case .packBits:
            let out = TIFFPackBits.decode(data.subdata(in: stored), expecting: whole)
            return try out.withUnsafeBytes { try padded($0, least: least) }
        case .deflate, .adobeDeflate:
            return try inflated(stored, least: least)
        }
    }

    private func padded(_ held: UnsafeRawBufferPointer, least: Int) throws -> [UInt8] {
        let whole = layout.block.bytes
        guard held.count >= least else { throw GeoTIFFTrouble.truncated }
        let kept = held.count >= whole ? whole : least
        return [UInt8](unsafeUninitializedCapacity: whole) { out, filled in
            UnsafeMutableRawBufferPointer(out).copyMemory(from: UnsafeRawBufferPointer(rebasing: held[..<kept]))
            out[kept..<whole].update(repeating: 0)
            filled = whole
        }
    }

    /// Most writers pad no strip, and the padding may be larger than the raster.
    private func inflated(_ stored: Range<Int>, least: Int) throws -> [UInt8] {
        let whole = layout.block.bytes
        do {
            return try inflated(stored, to: whole, least: least)
        } catch {
            guard layout.paddedBytes > whole else { throw error }
            return Array(try inflated(stored, to: layout.paddedBytes, least: layout.paddedBytes)[..<whole])
        }
    }

    private func inflated(_ stored: Range<Int>, to whole: Int, least: Int) throws -> [UInt8] {
        guard stored.count > 2 else { throw GeoTIFFTrouble.truncated }
        do {
            return try [UInt8](unsafeUninitializedCapacity: whole) { out, filled in
                let held = try data.withUnsafeBytes {
                    try Deflate.inflate(UnsafeRawBufferPointer(rebasing: $0[stored]), into: out)
                }
                guard held == whole || held == least else { throw GeoTIFFTrouble.truncated }
                out[held..<whole].update(repeating: 0)
                filled = whole
            }
        } catch {
            throw GeoTIFFTrouble.truncated
        }
    }
}
