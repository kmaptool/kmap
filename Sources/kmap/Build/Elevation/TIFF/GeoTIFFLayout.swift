/// The size of the raster and where its tiles are in the file. A strip is a tile as wide as the
/// raster.
struct GeoTIFFLayout {
    /// The largest published DEM tile is 3600 x 3600; a damaged header may have any number.
    private static let mostSamplesPerTile = 64 * 1024 * 1024
    private static let mostSamplesASide = 1 << 20

    let width: Int
    let height: Int
    let block: TIFFBlock
    let compression: TIFFCompression
    /// The bytes of each tile.
    let tiles: [Range<Int>]
    let tilesAcross: Int
    /// Of a tile as the header has it. More than the block where 1 strip is padded past the raster.
    let paddedBytes: Int
    private let stripped: Bool

    init(_ tags: GeoTIFFTags, bigEndian: Bool, fileSize: Int) throws {
        (width, height) = try Self.size(tags)
        guard try (tags.whole(.samplesPerPixel) ?? 1) == 1 else {
            throw GeoTIFFTrouble.unsupported("more than one band")
        }
        let order = try tags.whole(.fillOrder) ?? 1
        guard order == 1 else { throw GeoTIFFTrouble.unsupported("fill order \(order)") }
        let method = try tags.whole(.compression) ?? TIFFCompression.none.rawValue
        guard let compression = TIFFCompression(rawValue: method) else {
            throw GeoTIFFTrouble.unsupported("compression \(method)")
        }
        self.compression = compression
        let (sample, predictor) = try Self.sample(tags)

        stripped = !(tags.holds(.tileWidth) && tags.holds(.tileLength))
        let across = try stripped ? width : tags.whole(.tileWidth) ?? 0
        let rows = try (stripped ? tags.whole(.rowsPerStrip) : tags.whole(.tileLength)) ?? (stripped ? height : 0)
        let down = stripped ? min(rows, height) : rows
        tiles = try Self.tiles(tags, stripped: stripped, fileSize: fileSize)
        // A tile may be larger than the raster: the format pads it, and Copernicus north of 80 deg
        // is 720 samples wide in tiles of 1024.
        let (samples, overflow) = across.multipliedReportingOverflow(by: down)
        guard across > 0, down > 0, !overflow, samples <= Self.mostSamplesPerTile else {
            throw GeoTIFFTrouble.unsupported("tile geometry \(across) x \(down) in \(width) x \(height)")
        }
        block = TIFFBlock(
            width: across,
            height: down,
            sample: sample,
            predictor: predictor,
            bigEndian: bigEndian,
            nodata: tags.text(.gdalNodata).flatMap { Float($0) }
        )
        // Some writers put 2^32 - 1 rows in the only strip and pad nothing.
        paddedBytes = rows <= Self.mostSamplesPerTile / across ? across * rows * sample.size : block.bytes
        tilesAcross = (width + across - 1) / across
        guard tiles.count >= tilesAcross * ((height + down - 1) / down) else {
            throw GeoTIFFTrouble.unsupported("\(tiles.count) tile(s) for a \(width) x \(height) image")
        }
    }

    /// Whether the file leaves the tile out, as one without heights.
    func isLeftOut(_ tile: Int) -> Bool { tiles[tile] == 0..<0 }

    /// The fewest bytes a tile may unpack to. The last strip may hold only the rows left.
    func leastBytes(of tile: Int) -> Int {
        let rows = height - tile * block.height
        guard stripped, rows > 0, rows < block.height else { return block.bytes }
        return rows * block.width * block.sample.size
    }

    private static func size(_ tags: GeoTIFFTags) throws -> (width: Int, height: Int) {
        let width = try tags.whole(.imageWidth) ?? 0, height = try tags.whole(.imageLength) ?? 0
        guard width > 0, height > 0 else { throw GeoTIFFTrouble.unsupported("no image size") }
        guard width <= mostSamplesASide, height <= mostSamplesASide else {
            throw GeoTIFFTrouble.unsupported("image size \(width) x \(height)")
        }
        return (width, height)
    }

    private static func sample(_ tags: GeoTIFFTags) throws -> (TIFFSample, TIFFPredictor) {
        let bits = try tags.whole(.bitsPerSample) ?? 32
        guard bits == 32 || bits == 16 else { throw GeoTIFFTrouble.unsupported("\(bits) bits per sample") }
        let kind = try tags.whole(.sampleFormat) ?? TIFFSampleFormat.unsigned.rawValue
        guard let format = TIFFSampleFormat(rawValue: kind) else {
            throw GeoTIFFTrouble.unsupported("sample format \(kind)")
        }
        guard let sample = TIFFSample(bits: bits, format: format) else {
            throw GeoTIFFTrouble.unsupported("\(bits)-bit floating-point samples")
        }
        let filter = try tags.whole(.predictor) ?? TIFFPredictor.none.rawValue
        guard let predictor = TIFFPredictor(rawValue: filter) else {
            throw GeoTIFFTrouble.unsupported("predictor \(filter)")
        }
        guard predictor != .floatingPoint || format == .float else {
            throw GeoTIFFTrouble.unsupported("floating-point predictor with integer samples")
        }
        return (sample, predictor)
    }

    /// A file cut short is refused here, before any tile is read.
    private static func tiles(_ tags: GeoTIFFTags, stripped: Bool, fileSize: Int) throws -> [Range<Int>] {
        let offsets = tags.wholes(stripped ? .stripOffsets : .tileOffsets)
        let counts = tags.wholes(stripped ? .stripByteCounts : .tileByteCounts)
        guard !offsets.isEmpty, offsets.count == counts.count else {
            throw GeoTIFFTrouble.unsupported("no tile offsets")
        }
        // Each may be left out, but not all.
        guard counts.contains(where: { $0 != 0 }) else { throw GeoTIFFTrouble.unsupported("no samples") }
        // Tiles that share their bytes could unpack to any size.
        var left = fileSize
        return try zip(offsets, counts).map { offset, count in
            guard let offset, let count, count <= left, offset <= fileSize - count else {
                throw GeoTIFFTrouble.truncated
            }
            left -= count
            return offset..<(offset + count)
        }
    }
}
