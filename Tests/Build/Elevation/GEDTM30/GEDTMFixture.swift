import Foundation

@testable import kmap

/// A BigTIFF of the layout of GEDTM30: 4 tiles of 1024 pixels down and 4 or more across, pixel (0,
/// 0) centred on 10 E and 2 arc-seconds north of 45 N.
enum GEDTMFixture {
    static let nodata: Float = 3.4e38
    static let tile = 1024

    /// - Parameters:
    ///   - isEmpty: with tiles of 0 bytes, as of open sea.
    ///   - isArea: whether the tiepoint is of a corner of the pixel or of its centre.
    ///   - across: tiles in a row.
    ///   - shift: bytes before the tiles.
    ///   - north: arc-seconds from 45 N to the centre of the first pixel.
    ///   - east: arc-seconds from 10 E to it.
    static func file(
        sea: Bool = false,
        isEmpty: Bool = false,
        isArea: Bool = true,
        firstOffset: UInt64? = nil,
        north: Double = 2,
        east: Double = 0,
        across: Int = 4,
        shift: Int = 0
    ) -> Data {
        var body = [UInt8](repeating: 0, count: shift), offsets: [UInt64] = [], counts: [UInt64] = []
        func place(_ bytes: [UInt8]) -> UInt64 {
            let at = UInt64(16 + body.count)
            body += bytes
            return at
        }
        for index in 0..<across * 4 {
            let bytes = isEmpty ? [] : Deflate.deflate(raw(index, sea: sea)) ?? []
            offsets.append(place(bytes))
            counts.append(UInt64(bytes.count))
        }
        if let firstOffset { offsets[0] = firstOffset }
        let step = 1.0 / 3600, half = isArea ? step / 2 : 0
        let offsetsAt = place(offsets.flatMap { little($0, 8) })
        let countsAt = place(counts.flatMap { little($0, 4) })
        let scaleAt = place([step, step, 0].flatMap { little($0.bitPattern, 8) })
        let tieAt = place(
            [0, 0, 0, 10 + east * step - half, 45 + north * step + half, 0].flatMap { little($0.bitPattern, 8) }
        )
        let keysAt = place([1, 1, 0, 1, 1025, 0, 1, isArea ? 1 : 2].flatMap { little($0, 2) })
        let nodataAt = place(Array("3.4e38".utf8) + [0, 0, 0])
        let entries: [(tag: TIFFTag, type: TIFFFieldType, count: Int, field: UInt64)] = [
            (.imageWidth, .short, 1, UInt64(across * tile)), (.imageLength, .short, 1, UInt64(4 * tile)),
            (.bitsPerSample, .short, 1, 32), (.compression, .short, 1, 8), (.samplesPerPixel, .short, 1, 1),
            (.predictor, .short, 1, 2), (.tileWidth, .short, 1, UInt64(tile)), (.tileLength, .short, 1, UInt64(tile)),
            (.tileOffsets, .long8, offsets.count, offsetsAt), (.tileByteCounts, .long, counts.count, countsAt),
            (.sampleFormat, .short, 1, 3), (.modelPixelScale, .double, 3, scaleAt),
            (.modelTiepoint, .double, 6, tieAt), (.geoKeyDirectory, .short, 8, keysAt),
            (.gdalNodata, .text, 9, nodataAt)
        ]
        var out: [UInt8] = [0x49, 0x49, 43, 0, 8, 0, 0, 0]
        out += little(UInt64(16 + body.count), 8)
        out += body
        out += little(UInt64(entries.count), 8)
        for entry in entries.sorted(by: { $0.tag.rawValue < $1.tag.rawValue }) {
            out += little(UInt64(entry.tag.rawValue), 2)
            out += little(UInt64(entry.type.rawValue), 2)
            out += little(UInt64(entry.count), 8)
            out += little(entry.field, 8)
        }
        out += little(0, 8)
        return Data(out)
    }

    /// The height of a tile: 10.5, 20.5 and so on.
    static func height(of tile: Int) -> Float { Float(tile + 1) * 10 + 0.5 }

    /// With the horizontal predictor. Tile 0 has a hole at row 3, column 1 and -2.5 m at row 2,
    /// column 2.
    private static func raw(_ index: Int, sea: Bool) -> [UInt8] {
        let level = sea ? nodata : height(of: index)
        var bytes = [UInt8](repeating: 0, count: tile * tile * 4)
        func put(_ row: Int, _ column: Int, _ word: UInt32) {
            for (i, byte) in little(UInt64(word), 4).enumerated() { bytes[(row * tile + column) * 4 + i] = byte }
        }
        for row in 0..<tile { put(row, 0, level.bitPattern) }
        guard index == 0, !sea else { return bytes }
        for (row, column, height) in [(3, 1, nodata), (2, 2, Float(-2.5))] {
            put(row, column, height.bitPattern &- level.bitPattern)
            put(row, column + 1, level.bitPattern &- height.bitPattern)
        }
        return bytes
    }

    private static func little(_ value: UInt64, _ width: Int) -> [UInt8] {
        (0..<width).map { UInt8(truncatingIfNeeded: value >> (8 * UInt64($0))) }
    }
}
