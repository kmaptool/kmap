/// The raster of the first image and the place of its tile index.
struct GEDTM30Layout: Sendable {
    /// Past any real file, and short of an overflow.
    static let offsets: ClosedRange<Int64> = 0...(1 << 42)
    /// The globe is 1,296,000 pixels round.
    private static let sides = 1...(1 << 22)
    private static let tileSides = 1...4096

    let width: Int
    let height: Int
    let tile: TIFFBlock
    let tileOffsets: GEDTM30Column
    let tileSizes: GEDTM30Column
    /// The centre of pixel (0, 0) and the size of a pixel, in degrees.
    let firstLon: Double
    let firstLat: Double
    let step: Double
    let nodata: Float?

    init(_ tags: GEDTM30Tags) async throws {
        let predictor = try await Self.predictor(tags)
        tileOffsets = try tags.column(.tileOffsets)
        tileSizes = try tags.column(.tileByteCounts)
        (firstLon, firstLat, step) = try await Self.placement(tags)
        width = try await tags.required(.imageWidth)
        height = try await tags.required(.imageLength)
        tile = TIFFBlock(
            width: try await tags.required(.tileWidth),
            height: try await tags.required(.tileLength),
            sample: .float32,
            predictor: predictor,
            bigEndian: tags.order.bigEndian
        )
        nodata = try await tags.text(.gdalNodata).flatMap { Float($0) }
        guard Self.sides.contains(width), Self.sides.contains(height),
            Self.tileSides.contains(tile.width), Self.tileSides.contains(tile.height),
            tileCount == tilesAcross * ((height + tile.height - 1) / tile.height), tileSizes.count == tileCount
        else { throw GEDTM30Trouble.unsupported("tile grid") }
    }

    var tileCount: Int { tileOffsets.count }
    var tilesAcross: Int { (width + tile.width - 1) / tile.width }

    /// The pixel of the north-west node of a cell.
    func corner(of cell: DegreeCell) throws -> (row: Int, column: Int) {
        let column = (Double(cell.lon) - firstLon) / step, row = (firstLat - Double(cell.lat + 1)) / step
        guard abs(column - column.rounded()) < 0.01, abs(row - row.rounded()) < 0.01 else {
            throw GEDTM30Trouble.unsupported("pixel centres not on the arc-second grid")
        }
        return (Int(row.rounded()), Int(column.rounded()))
    }

    /// The tiles under a cell. None unless the raster has the cell whole.
    func tiles(under cell: DegreeCell) throws -> [Int] {
        let (row, column) = try corner(of: cell), side = HGTGrid.oneArcSecond.side
        guard row >= 0, column >= 0, row + side <= height, column + side <= width else { return [] }
        let columns = (column / tile.width)...((column + side - 1) / tile.width)
        return ((row / tile.height)...((row + side - 1) / tile.height)).flatMap { row in
            columns.map { row * tilesAcross + $0 }
        }
    }

    /// Refuses the samples not read.
    private static func predictor(_ tags: GEDTM30Tags) async throws -> TIFFPredictor {
        switch TIFFCompression(rawValue: try await tags.required(.compression)) {
        case .deflate, .adobeDeflate: break
        default: throw GEDTM30Trouble.unsupported("compression")
        }
        guard try await tags.required(.bitsPerSample) == 32,
            try await tags.whole(.sampleFormat) == TIFFSampleFormat.float.rawValue
        else { throw GEDTM30Trouble.unsupported("samples other than float32") }
        guard try await tags.whole(.samplesPerPixel) ?? 1 == 1 else {
            throw GEDTM30Trouble.unsupported("several bands")
        }
        let filter = try await tags.whole(.predictor) ?? TIFFPredictor.none.rawValue
        switch TIFFPredictor(rawValue: filter) {
        case .none?: return .none
        case .horizontal: return .horizontal
        default: throw GEDTM30Trouble.unsupported("predictor \(filter)")
        }
    }

    private static func placement(
        _ tags: GEDTM30Tags
    ) async throws -> (firstLon: Double, firstLat: Double, step: Double) {
        let scale = try await tags.numbers(.modelPixelScale), tie = try await tags.numbers(.modelTiepoint)
        guard scale.count >= 2, tie.count >= 6, scale[0] > 0, abs(scale[0] - scale[1]) < 1e-12,
            abs(scale[0] * Double(HGTGrid.arcSecondsPerDegree) - 1) < 1e-6
        else { throw GEDTM30Trouble.unsupported("not 1 arc-second") }
        // The tiepoint is the corner of a pixel, or its centre in a raster of points.
        let isCentre = TIFFRasterType(geoKeys: try await tags.numbers(.geoKeyDirectory)) == .point
        let half = isCentre ? 0 : 0.5
        let lon = tie[3] + (half - tie[0]) * scale[0], lat = tie[4] - (half - tie[1]) * scale[1]
        guard lon.isFinite, lat.isFinite, abs(lon) <= 360, abs(lat) <= 180 else {
            throw GEDTM30Trouble.unsupported("tiepoint off the globe")
        }
        return (lon, lat, scale[0])
    }
}
