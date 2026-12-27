import XCTest

@testable import kmap

/// A damaged file is refused before it takes memory or traps.
final class GeoTIFFDamageTests: XCTestCase {
    /// 1 band of Int16 in 1 tile.
    private func open(
        width: TIFFEntry = TIFFBuilder.short(.imageWidth, 1),
        tile: Int = 1,
        scale: [Double] = [1.0 / 3600, 1.0 / 3600, 0],
        tie: [Double] = [0, 0, 0, 30, 46, 0]
    ) throws -> GeoTIFF {
        let size = 2 * tile * tile
        let file = TIFFBuilder.file(
            { at in
                [
                    width, TIFFBuilder.short(.imageLength, tile), TIFFBuilder.short(.bitsPerSample, 16),
                    TIFFBuilder.short(.compression, 1), TIFFBuilder.short(.sampleFormat, 2),
                    TIFFBuilder.short(.tileWidth, tile), TIFFBuilder.short(.tileLength, tile),
                    TIFFBuilder.long(.tileOffsets, [at]), TIFFBuilder.long(.tileByteCounts, [size]),
                    TIFFBuilder.double(.modelPixelScale, scale), TIFFBuilder.double(.modelTiepoint, tie)
                ]
            },
            body: [UInt8](repeating: 0x11, count: size)
        )
        let url = try scratchFolder().appendingPathComponent("damaged.tif")
        try FileTools.write(file, to: url)
        return try GeoTIFF(contentsOf: url)
    }

    func testAnOrdinaryFileOpens() throws {
        XCTAssertEqual(try open(width: TIFFBuilder.short(.imageWidth, 2), tile: 2).width, 2)
    }

    /// A row of it would be gigabytes.
    func testASizeItsTilesDoNotHoldIsRefused() {
        XCTAssertThrowsError(try open(width: TIFFBuilder.double(.imageWidth, [9e14])))
        XCTAssertThrowsError(try open(width: TIFFBuilder.long(.imageWidth, [0xFFFF_FFFF])))
    }

    func testAPlaceOffTheGlobeIsRefused() {
        XCTAssertThrowsError(try open(scale: [1e300, 1e300, 0]))
        XCTAssertThrowsError(try open(tie: [0, 0, 0, 1e17, 47, 0]))
    }

    /// A raster of 4 x 1 samples in 4 tiles.
    private func row(
        offsets: (Int) -> [Int],
        bytes: Int = 2,
        counts: [Int]? = nil,
        more: [TIFFEntry] = [],
        body: [UInt8]
    ) throws -> GeoTIFF {
        let second = 1.0 / 3600
        let file = TIFFBuilder.file(
            { at in
                [
                    TIFFBuilder.short(.imageWidth, 4), TIFFBuilder.short(.imageLength, 1),
                    TIFFBuilder.short(.bitsPerSample, 16), TIFFBuilder.short(.compression, 1),
                    TIFFBuilder.short(.sampleFormat, 2), TIFFBuilder.short(.tileWidth, 1),
                    TIFFBuilder.short(.tileLength, bytes / 2), TIFFBuilder.long(.tileOffsets, offsets(at)),
                    TIFFBuilder.long(.tileByteCounts, counts ?? Array(repeating: bytes, count: 4)),
                    TIFFBuilder.double(.modelPixelScale, [second, second, 0]),
                    TIFFBuilder.double(.modelTiepoint, [0, 0, 0, 30, 46, 0])
                ] + more
            },
            body: body
        )
        let url = try scratchFolder().appendingPathComponent("row.tif")
        try FileTools.write(file, to: url)
        return try GeoTIFF(contentsOf: url)
    }

    /// A small file could unpack to any size.
    func testTilesThatShareTheirBytesAreRefused() throws {
        let body = [UInt8](repeating: 1, count: 4096)
        XCTAssertNoThrow(try row(offsets: { at in (0..<4).map { at + $0 * 1024 } }, bytes: 1024, body: body))
        XCTAssertThrowsError(try row(offsets: { Array(repeating: $0, count: 4) }, bytes: 4096, body: body)) { error in
            guard case GeoTIFFTrouble.truncated = error else { return XCTFail("\(error)") }
        }
    }

    /// Together the sizes are past the largest whole number.
    func testTileSizesPastAnyFileAreRefused() throws {
        let many = 20_000
        let file = TIFFBuilder.file { _ in
            [
                TIFFBuilder.short(.imageWidth, 1), TIFFBuilder.short(.imageLength, 1),
                TIFFBuilder.short(.bitsPerSample, 16), TIFFBuilder.short(.sampleFormat, 2),
                TIFFBuilder.short(.tileWidth, 1), TIFFBuilder.short(.tileLength, 1),
                TIFFBuilder.long(.tileOffsets, Array(repeating: 8, count: many)),
                TIFFBuilder.double(.tileByteCounts, Array(repeating: 9e14, count: many)),
                TIFFBuilder.double(.modelPixelScale, [1.0 / 3600, 1.0 / 3600, 0]),
                TIFFBuilder.double(.modelTiepoint, [0, 0, 0, 30, 46, 0])
            ]
        }
        let url = try scratchFolder().appendingPathComponent("sizes.tif")
        try FileTools.write(file, to: url)
        XCTAssertThrowsError(try GeoTIFF(contentsOf: url)) { error in
            guard case GeoTIFFTrouble.truncated = error else { return XCTFail("\(error)") }
        }
    }

    func testBitsInTheOtherOrderAreRefused() throws {
        let body = [UInt8](repeating: 1, count: 8), places = { (at: Int) in (0..<4).map { at + $0 * 2 } }
        XCTAssertNoThrow(try row(offsets: places, more: [TIFFBuilder.short(.fillOrder, 1)], body: body))
        XCTAssertThrowsError(try row(offsets: places, more: [TIFFBuilder.short(.fillOrder, 2)], body: body)) {
            XCTAssertEqual("\($0)", "unsupported GeoTIFF: fill order 2")
        }
    }

    func testTheFirstOfRepeatedTagsCounts() throws {
        let body = [UInt8](repeating: 1, count: 8), places = { (at: Int) in (0..<4).map { at + $0 * 2 } }
        XCTAssertEqual(try row(offsets: places, more: [TIFFBuilder.short(.imageWidth, 2)], body: body).width, 4)
    }

    /// Taken as absent, it would have the default value, and the samples would be read as others.
    func testAKnownTagThatDoesNotReadIsRefused() throws {
        let body = [UInt8](repeating: 1, count: 8), places = { (at: Int) in (0..<4).map { at + $0 * 2 } }
        func entry(_ type: TIFFFieldType, _ count: Int, _ bytes: [UInt8]) -> TIFFEntry {
            TIFFEntry(tag: TIFFTag.predictor.rawValue, type: type, count: count, bytes: bytes)
        }
        XCTAssertNoThrow(try row(offsets: places, more: [entry(.short, 1, [1, 0])], body: body))
        for entry in [
            entry(.text, 1, [1]), entry(.signedShort, 1, [2, 0]), entry(.short, 0, []),
            entry(.short, 1 << 30, [1, 0]), TIFFBuilder.double(.predictor, [1.5])
        ] {
            XCTAssertThrowsError(try row(offsets: places, more: [entry], body: body), "\(entry)") { error in
                guard case GeoTIFFTrouble.unsupported("tag 317 has an unreadable value") = error else {
                    return XCTFail("\(error)")
                }
            }
        }
        // Of a tag that is not read any type is taken.
        let other = TIFFEntry(tag: 65000, type: .signedRational, count: 0, bytes: [])
        XCTAssertNoThrow(try row(offsets: places, more: [other], body: body))
    }

    func testASampleWithoutAHeightIsNoNumber() throws {
        let body: [UInt8] = [0xF1, 0xD8, 5, 0, 0, 0, 0xF1, 0xD8], places = { (at: Int) in (0..<4).map { at + $0 * 2 } }
        XCTAssertEqual(try row(offsets: places, body: body).row(0), [-9999, 5, 0, -9999])
        let marked = try row(offsets: places, more: [TIFFBuilder.text(.gdalNodata, "-9999 ")], body: body).row(0)
        XCTAssertEqual(marked.map(\.isNaN), [true, false, false, true])
        XCTAssertEqual(Array(marked[1...2]), [5, 0])
    }

    /// GDAL writes a tile without heights so.
    func testATileLeftOutHasNoHeights() throws {
        let body: [UInt8] = [5, 0, 6, 0], places = { (at: Int) in [at, 0, 0, at + 2] }, counts = [2, 0, 0, 2]
        XCTAssertEqual(try row(offsets: places, counts: counts, body: body).row(0), [5, 0, 0, 6])
        let nodata = TIFFBuilder.text(.gdalNodata, "-9999")
        let marked = try row(offsets: places, counts: counts, more: [nodata], body: body).row(0)
        XCTAssertEqual(marked.map(\.isNaN), [false, true, true, false])
        let cut = try row(offsets: { [$0, $0 + 2, 0, $0 + 2] }, counts: counts, body: body)
        XCTAssertThrowsError(try cut.row(0), "it has a place and no bytes")
        // A zeroed table would make a cell of 0 m.
        XCTAssertThrowsError(try row(offsets: { _ in [0, 0, 0, 0] }, counts: [0, 0, 0, 0], body: body)) {
            guard case GeoTIFFTrouble.unsupported("no samples") = $0 else { return XCTFail("\($0)") }
        }
    }

    /// Of an area where the file does not have it.
    func testThePlaceOfASampleIsTheCentreOfItsArea() throws {
        let half = 0.5 / 3600, key = TIFFBuilder.short(.geoKeyDirectory, 1, 1, 0, 1, 1025, 0, 1, 2)
        let places = { (at: Int) in (0..<4).map { at + $0 * 2 } }, body = [UInt8](repeating: 0, count: 8)
        XCTAssertEqual(try row(offsets: places, body: body).placement.originLon, 30 + half, accuracy: 1e-9)
        XCTAssertEqual(try row(offsets: places, more: [key], body: body).placement.originLon, 30, accuracy: 1e-9)
    }
}
