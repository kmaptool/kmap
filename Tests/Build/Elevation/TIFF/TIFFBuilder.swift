import XCTest

@testable import kmap

/// A little-endian classic TIFF of the tags given, however wrong they are.
enum TIFFBuilder {
    static func short(_ tag: TIFFTag, _ values: Int...) -> TIFFEntry { short(tag, values) }

    static func short(_ tag: TIFFTag, _ values: [Int]) -> TIFFEntry {
        TIFFEntry(tag: tag.rawValue, type: .short, count: values.count, bytes: values.flatMap { little($0, 2) })
    }

    static func long(_ tag: TIFFTag, _ values: [Int]) -> TIFFEntry {
        TIFFEntry(tag: tag.rawValue, type: .long, count: values.count, bytes: values.flatMap { little($0, 4) })
    }

    static func text(_ tag: TIFFTag, _ value: String) -> TIFFEntry {
        let bytes = Array(value.utf8) + [0]
        return TIFFEntry(tag: tag.rawValue, type: .text, count: bytes.count, bytes: bytes)
    }

    static func double(_ tag: TIFFTag, _ values: [Double]) -> TIFFEntry {
        let bytes = values.flatMap { little(Int(bitPattern: UInt(truncatingIfNeeded: $0.bitPattern)), 8) }
        return TIFFEntry(tag: tag.rawValue, type: .double, count: values.count, bytes: bytes)
    }

    /// The directory at 8, its long values, then `body`.
    /// - Parameter entries: those of a file whose body is at the place given.
    static func file(_ entries: (Int) -> [TIFFEntry], body: [UInt8] = []) -> Data {
        func head(_ place: Int) -> [UInt8] {
            let entries = entries(place).sorted { $0.tag < $1.tag }
            let valuesAt = 8 + 2 + entries.count * 12 + 4
            var directory = little(entries.count, 2), values: [UInt8] = []
            for entry in entries {
                directory += little(entry.tag, 2)
                directory += little(entry.type.rawValue, 2)
                directory += little(entry.count, 4)
                if entry.bytes.count <= 4 {
                    directory += entry.bytes + [UInt8](repeating: 0, count: 4 - entry.bytes.count)
                } else {
                    directory += little(valuesAt + values.count, 4)
                    values += entry.bytes
                }
            }
            var head: [UInt8] = [0x49, 0x49]
            head += little(42, 2)
            head += little(8, 4)
            head += directory
            head += little(0, 4)
            return head + values
        }
        return Data(head(head(0).count) + body)
    }

    /// The raster of a cell, of 1 height, in 4 strips.
    /// - Parameters:
    ///   - byte: each byte of a sample: 0x43 is 195 m, 0x44 is 785 m.
    ///   - lonStep: in arc-seconds.
    ///   - broken: a strip that does not unpack.
    static func wholeCell(_ cell: DegreeCell, of byte: UInt8, lonStep: Double = 1, broken: Int? = nil) throws -> Data {
        let width = Int(3600 / lonStep), strips = 4, rows = 3600 / strips, second = 1.0 / 3600
        let raw = [UInt8](repeating: byte, count: width * rows * MemoryLayout<Float>.size)
        let strip = try XCTUnwrap(Deflate.deflate(raw)), garbage = [UInt8](repeating: 0xFF, count: strip.count)
        return file(
            { at in
                [
                    long(.imageWidth, [width]), long(.imageLength, [3600]), short(.bitsPerSample, 32),
                    short(.compression, 8), short(.sampleFormat, 3), long(.rowsPerStrip, [rows]),
                    long(.stripOffsets, (0..<strips).map { at + $0 * strip.count }),
                    long(.stripByteCounts, Array(repeating: strip.count, count: strips)),
                    double(.modelPixelScale, [lonStep * second, second, 0]),
                    double(.modelTiepoint, [0, 0, 0, Double(cell.lon), Double(cell.lat + 1), 0]),
                    short(.geoKeyDirectory, 1, 1, 0, 1, 1025, 0, 1, 2)
                ]
            },
            body: (0..<strips).flatMap { $0 == broken ? garbage : strip }
        )
    }

    /// The raster of a cell with heights in its north-west corner alone. They are in the first
    /// tile, and the others are left out.
    /// - Parameter steps: in arc-seconds.
    static func cell(
        _ cell: DegreeCell,
        width: Int,
        height: Int,
        steps: (lon: Double, lat: Double),
        _ heights: (_ row: Int, _ column: Int) -> Float
    ) -> Data {
        let second = 1.0 / 3600, side = 16
        let columns = Int((3600 / steps.lon).rounded()), rows = Int((3600 / steps.lat).rounded())
        let across = (width + side - 1) / side * side, down = (height + side - 1) / side * side
        let tiles = ((columns + across - 1) / across) * ((rows + down - 1) / down)
        var body: [UInt8] = []
        body.reserveCapacity(across * down * 4)
        for row in 0..<down {
            for column in 0..<across {
                let sample = row < height && column < width ? heights(row, column) : .nan
                withUnsafeBytes(of: sample.bitPattern.littleEndian) { body.append(contentsOf: $0) }
            }
        }
        let left = [Int](repeating: 0, count: tiles - 1)
        return file(
            { at in
                [
                    long(.imageWidth, [columns]), long(.imageLength, [rows]), short(.bitsPerSample, 32),
                    short(.compression, 1), short(.sampleFormat, 3), long(.tileWidth, [across]),
                    long(.tileLength, [down]), long(.tileOffsets, [at] + left),
                    long(.tileByteCounts, [body.count] + left),
                    double(.modelPixelScale, [steps.lon * second, steps.lat * second, 0]),
                    double(.modelTiepoint, [0, 0, 0, Double(cell.lon), Double(cell.lat + 1), 0]),
                    short(.geoKeyDirectory, 1, 1, 0, 1, 1025, 0, 1, 2), text(.gdalNodata, "-32768")
                ]
            },
            body: body
        )
    }

    private static func little(_ value: Int, _ size: Int) -> [UInt8] {
        (0..<size).map { UInt8(truncatingIfNeeded: value >> (8 * $0)) }
    }
}
