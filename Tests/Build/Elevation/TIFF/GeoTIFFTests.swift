import XCTest

@testable import kmap

/// Copernicus: Float32, DEFLATE, predictor 3, samples on the nodes, tiles of 1024. ALOS: Int16, not
/// compressed, a row a strip, samples half a step off the nodes.
final class GeoTIFFTests: XCTestCase {
    private var directory = URL(fileURLWithPath: "/tmp")

    override func setUpWithError() throws {
        directory = URL(fileURLWithPath: NSTemporaryDirectory())
            .appendingPathComponent("kmap-tiff-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
    }

    override func tearDownWithError() throws {
        try? FileManager.default.removeItem(at: directory)
    }

    // MARK: A file built by hand

    private typealias Fixture = TIFFFixture

    private func write(_ fixture: Fixture, as name: String = "tile.tif") throws -> URL {
        try TIFFFixture.write(fixture, into: directory, as: name)
    }

    private func ramp(_ width: Int, _ height: Int) -> [Float] {
        (0..<(width * height)).map { Float($0 * 10) }
    }

    // MARK: Reading one

    func testTheSamplesComeBackWhereTheyWerePut() throws {
        var fixture = Fixture()
        fixture.samples = ramp(4, 3)
        let tiff = try GeoTIFF(contentsOf: try write(fixture))
        XCTAssertEqual(tiff.width, 4)
        XCTAssertEqual(tiff.height, 3)
        for row in 0..<3 {
            XCTAssertEqual(try tiff.row(row), (0..<4).map { Float((row * 4 + $0) * 10) })
            for column in 0..<4 {
                XCTAssertEqual(
                    try tiff.value(row: row, column: column),
                    Float((row * 4 + column) * 10)
                )
            }
        }
    }

    /// The fixture writes only sane headers.
    private func patchTag(_ url: URL, tag: Int, value: UInt32) throws {
        var bytes = [UInt8](try Data(contentsOf: url))
        let big = bytes[0] == 0x4D
        func u16(_ at: Int) -> Int {
            big ? Int(bytes[at]) << 8 | Int(bytes[at + 1]) : Int(bytes[at]) | Int(bytes[at + 1]) << 8
        }
        func u32(_ at: Int) -> Int { big ? u16(at) << 16 | u16(at + 2) : u16(at) | u16(at + 2) << 16 }
        let directory = u32(4)
        let count = u16(directory)
        for i in 0..<count {
            let entry = directory + 2 + i * 12
            guard u16(entry) == tag else { continue }
            let out =
                big
                ? [UInt8(value >> 24), UInt8(value >> 16 & 0xFF), UInt8(value >> 8 & 0xFF), UInt8(value & 0xFF)]
                : [UInt8(value & 0xFF), UInt8(value >> 8 & 0xFF), UInt8(value >> 16 & 0xFF), UInt8(value >> 24)]
            bytes.replaceSubrange((entry + 8)..<(entry + 12), with: out)
            try FileTools.write(Data(bytes), to: url)
            return
        }
        XCTFail("tag \(tag) not in the file")
    }

    func testAZeroTileWidthIsRefusedRatherThanDividingByIt() throws {
        var fixture = Fixture()
        fixture.samples = ramp(4, 3)
        fixture.tile = (width: 2, height: 2)
        let url = try write(fixture)
        try patchTag(url, tag: 322, value: 0)
        XCTAssertThrowsError(try GeoTIFF(contentsOf: url))
    }

    func testATileWiderAndTallerThanTheImageIsReadAsPadded() throws {
        // The DEM tiles north of 80 deg are 720 samples wide in tiles of 1024.
        var plain = Fixture()
        plain.width = 5
        plain.height = 3
        plain.bits = 32
        plain.format = 3
        plain.predictor = 3
        plain.samples = ramp(5, 3)
        var padded = plain
        padded.tile = (width: 16, height: 16)
        let expected = try GeoTIFF(contentsOf: try write(plain, as: "plain.tif"))
        let tiff = try GeoTIFF(contentsOf: try write(padded, as: "padded.tif"))
        for row in 0..<3 {
            for column in 0..<5 {
                XCTAssertEqual(try tiff.value(row: row, column: column), try expected.value(row: row, column: column))
            }
        }
    }

    func testATileTooLargeToHoldIsRefusedWithoutOverflowing() throws {
        var fixture = Fixture()
        fixture.samples = ramp(4, 3)
        fixture.tile = (width: 2, height: 2)
        let url = try write(fixture)
        try patchTag(url, tag: 322, value: UInt32.max)
        try patchTag(url, tag: 323, value: UInt32.max)
        XCTAssertThrowsError(try GeoTIFF(contentsOf: url))
    }

    func testAStripCountPastAnyRasterMeansOneStrip() throws {
        // Some writers put 2^32 - 1 in RowsPerStrip of a single strip.
        var fixture = Fixture()
        fixture.samples = ramp(4, 3)
        let url = try write(fixture)
        try patchTag(url, tag: 278, value: UInt32.max)
        let tiff = try GeoTIFF(contentsOf: url)
        XCTAssertEqual(try tiff.value(row: 2, column: 3), 110)
    }

    func testATileClaimingMoreRowsThanItsBytesHoldIsRefusedAtTheRead() throws {
        // Padding may be taller than the raster. Too few bytes are refused.
        var fixture = Fixture()
        fixture.samples = ramp(4, 3)
        fixture.tile = (width: 2, height: 2)
        let url = try write(fixture)
        try patchTag(url, tag: 323, value: 1 << 20)
        let tiff = try GeoTIFF(contentsOf: url)
        XCTAssertThrowsError(try tiff.value(row: 0, column: 0))
    }

    func testAskingOutsideTheRasterAnswersNothingRatherThanRubbish() throws {
        var fixture = Fixture()
        fixture.samples = ramp(4, 3)
        let tiff = try GeoTIFF(contentsOf: try write(fixture))
        XCTAssertNil(try tiff.value(row: -1, column: 0))
        XCTAssertNil(try tiff.value(row: 3, column: 0))
        XCTAssertNil(try tiff.value(row: 0, column: 4))
        XCTAssertNil(try tiff.value(row: 0, column: -1))
        XCTAssertTrue(try tiff.row(3).isEmpty)
    }

    func testAPointRegisteredFileIsReadAtItsStatedCorner() throws {
        // As in Copernicus: the tiepoint is the sample itself.
        var fixture = Fixture()
        fixture.samples = ramp(4, 3)
        let tiff = try GeoTIFF(contentsOf: try write(fixture))
        XCTAssertEqual(tiff.placement.originLon, 33.0, accuracy: 1e-12)
        XCTAssertEqual(tiff.placement.originLat, 45.0, accuracy: 1e-12)
        XCTAssertEqual(tiff.placement.stepLon, 0.25, accuracy: 1e-12)
        // Rows run southwards.
        XCTAssertEqual(tiff.placement.stepLat, -0.25, accuracy: 1e-12)
    }

    func testATiepointMayBeOfAnySample() throws {
        var fixture = Fixture()
        fixture.samples = ramp(4, 3)
        fixture.tie = (column: 2, row: 1)
        let tiff = try GeoTIFF(contentsOf: try write(fixture))
        XCTAssertEqual(tiff.placement.originLon, 32.5, accuracy: 1e-12)
        XCTAssertEqual(tiff.placement.originLat, 45.25, accuracy: 1e-12)
    }

    func testAnAreaRegisteredFileIsShiftedHalfAStepOntoItsSamples() throws {
        // As in ALOS. Read as a point, it would be shifted by half a pixel.
        var fixture = Fixture()
        fixture.samples = ramp(4, 3)
        fixture.rasterType = 1
        let tiff = try GeoTIFF(contentsOf: try write(fixture))
        XCTAssertEqual(tiff.placement.originLon, 33.125, accuracy: 1e-12)
        XCTAssertEqual(tiff.placement.originLat, 44.875, accuracy: 1e-12)
    }

    // MARK: The shapes a file comes in

    func testATiledFileReadsTheSameAsAStrippedOne() throws {
        var stripped = Fixture()
        stripped.width = 6; stripped.height = 5; stripped.samples = ramp(6, 5)
        var tiled = stripped
        tiled.tile = (width: 4, height: 4)  // 2 across, 2 down, both cut
        let a = try GeoTIFF(contentsOf: try write(stripped, as: "a.tif"))
        let b = try GeoTIFF(contentsOf: try write(tiled, as: "b.tif"))
        for row in 0..<5 {
            XCTAssertEqual(try a.row(row), try b.row(row), "row \(row)")
        }
    }

    func testSeveralStripsAreJoinedBackIntoOneImage() throws {
        var fixture = Fixture()
        fixture.width = 4; fixture.height = 6; fixture.samples = ramp(4, 6)
        fixture.tile = (width: 4, height: 2)  // 3 strips
        let tiff = try GeoTIFF(contentsOf: try write(fixture))
        XCTAssertEqual(try tiff.row(5), [200, 210, 220, 230])
    }

    /// 5 rows in strips of 2 end in a strip of 1: read whole, at both sizes and predictors.
    func testAShortLastStripIsReadToTheImagesLastRow() throws {
        for (bits, format, predictor) in [(16, 2, 1), (32, 3, 1), (32, 3, 2), (16, 2, 2)] {
            var fixture = Fixture()
            fixture.width = 4; fixture.height = 5; fixture.samples = ramp(4, 5)
            fixture.bits = bits; fixture.format = format; fixture.predictor = predictor
            fixture.rowsPerStrip = 2
            let tiff = try GeoTIFF(contentsOf: try write(fixture, as: "short-\(bits)-\(predictor).tif"))
            for row in 0..<5 {
                XCTAssertEqual(try tiff.row(row), Array(fixture.samples[(row * 4)..<(row * 4 + 4)]), "row \(row)")
            }
            XCTAssertNil(try tiff.value(row: 5, column: 0), "past the image, not the strip's padding")
        }
    }

    private func strip(of raw: [UInt8], rows: Int, packed: Bool) throws -> URL {
        let body = packed ? try XCTUnwrap(Deflate.deflate(raw)) : raw
        let file = TIFFBuilder.file(
            { at in
                [
                    TIFFBuilder.long(.imageWidth, [4]), TIFFBuilder.long(.imageLength, [2]),
                    TIFFBuilder.short(.bitsPerSample, 16), TIFFBuilder.short(.compression, packed ? 8 : 1),
                    TIFFBuilder.short(.sampleFormat, 2), TIFFBuilder.long(.rowsPerStrip, [rows]),
                    TIFFBuilder.long(.stripOffsets, [at]), TIFFBuilder.long(.stripByteCounts, [body.count]),
                    TIFFBuilder.double(.modelPixelScale, [1, 1, 0]),
                    TIFFBuilder.double(.modelTiepoint, [0, 0, 0, 33, 45, 0])
                ]
            },
            body: body
        )
        let url = directory.appendingPathComponent("strip-\(UUID().uuidString).tif")
        try file.write(to: url)
        return url
    }

    /// 1 strip for an image of 2 rows, of 3 rows or of too few.
    func testAStripPaddedPastTheImageIsReadAndAShortOneRefused() throws {
        let raw: [UInt8] = (0..<12).flatMap { [$0, 0] }
        for packed in [false, true] {
            XCTAssertEqual(try GeoTIFF(contentsOf: strip(of: raw, rows: 3, packed: packed)).row(1), [4, 5, 6, 7])
            for rows in [2, 3] {
                let short = try GeoTIFF(contentsOf: strip(of: Array(raw.prefix(14)), rows: rows, packed: packed))
                XCTAssertThrowsError(try short.row(1))
            }
        }
    }

    /// The memory is that of the image, not of the rows that the header names.
    func testAStripThatIsNotPaddedMayNameAnyRows() throws {
        let raw: [UInt8] = (0..<8).flatMap { [$0, 0] }
        for packed in [false, true] {
            for rows in [3, 65535, 0xFFFF_FFFF] {
                let tiff = try GeoTIFF(contentsOf: strip(of: raw, rows: rows, packed: packed))
                XCTAssertEqual(try tiff.row(1), [4, 5, 6, 7], "\(rows)")
                XCTAssertNil(try tiff.value(row: 2, column: 0))
            }
        }
    }

    /// A strip shorter than the rows the image has left is still refused.
    func testAStripShortOfTheImagesRowsIsRefused() throws {
        var fixture = Fixture()
        fixture.width = 4; fixture.height = 5; fixture.samples = ramp(4, 5)
        fixture.rowsPerStrip = 2
        let url = try write(fixture)
        // RowsPerStrip raised to 4: the first strip, of 2 rows, now holds too few.
        try patchTag(url, tag: 278, value: 4)
        let tiff = try GeoTIFF(contentsOf: url)
        XCTAssertThrowsError(try tiff.value(row: 0, column: 0))
    }

    func testAFloatingPointFileIsReadAsWrittenIncludingItsFractions() throws {
        var fixture = Fixture()
        fixture.bits = 32; fixture.format = 3
        fixture.samples = [1.5, -2.25, 1000.75, 0, -0.5, 8_848.5, 3, 4, 5, 6, 7, 8]
        let tiff = try GeoTIFF(contentsOf: try write(fixture))
        XCTAssertEqual(try tiff.row(0), [1.5, -2.25, 1000.75, 0])
        XCTAssertEqual(try tiff.value(row: 1, column: 1), 8_848.5)
    }

    func testNegativeHeightsSurviveASixteenBitFile() throws {
        // A height below the sea, 65106 if read unsigned.
        var fixture = Fixture()
        fixture.samples = [-430, -1, 0, 1, 2, 3, 4, 5, 6, 7, 8, 9]
        let tiff = try GeoTIFF(contentsOf: try write(fixture))
        XCTAssertEqual(try tiff.row(0), [-430, -1, 0, 1])
    }

    func testABigEndianFileIsReadTheSameWayRoundAsALittleEndianOne() throws {
        var little = Fixture()
        little.samples = ramp(4, 3)
        var big = little
        big.bigEndian = true
        let a = try GeoTIFF(contentsOf: try write(little, as: "l.tif"))
        let b = try GeoTIFF(contentsOf: try write(big, as: "b.tif"))
        XCTAssertEqual(try a.row(1), try b.row(1))
        XCTAssertEqual(a.placement.originLon, b.placement.originLon, accuracy: 1e-12)
    }

    // MARK: Predictors

    func testTheHorizontalPredictorIsUndoneSampleBySample() throws {
        // Predictor 2 is of samples, not bytes.
        var fixture = Fixture()
        fixture.predictor = 2
        fixture.samples = [100, 500, 300, -50, 0, 1, 2, 3, 4, 5, 6, 7]
        let tiff = try GeoTIFF(contentsOf: try write(fixture))
        XCTAssertEqual(try tiff.row(0), [100, 500, 300, -50])
        XCTAssertEqual(try tiff.row(1), [0, 1, 2, 3])
    }

    func testTheHorizontalPredictorUndoesFloatWordsAsIntegers() throws {
        // As in FABDEM and GEDTM30: float32 under predictor 2, differenced as integers.
        for bigEndian in [false, true] {
            var fixture = Fixture()
            fixture.bits = 32; fixture.format = 3; fixture.predictor = 2; fixture.bigEndian = bigEndian
            fixture.samples = [1.5, 900.25, -12.5, 0, 3806.5, -9999, 0.125, 7, 8, 9, 10, 11]
            let tiff = try GeoTIFF(contentsOf: try write(fixture, as: "p2-\(bigEndian).tif"))
            XCTAssertEqual(try tiff.row(0), [1.5, 900.25, -12.5, 0], "big endian \(bigEndian)")
            XCTAssertEqual(try tiff.row(1), [3806.5, -9999, 0.125, 7], "big endian \(bigEndian)")
        }
    }

    func testTheFloatingPointPredictorIsUndoneInBothItsPasses() throws {
        // Predictor 3 puts the bytes in columns and then differences them.
        var fixture = Fixture()
        fixture.bits = 32; fixture.format = 3; fixture.predictor = 3
        fixture.samples = [1.5, 900.25, -12.5, 0, 4, 5, 6, 7, 8, 9, 10, 11]
        let tiff = try GeoTIFF(contentsOf: try write(fixture))
        XCTAssertEqual(try tiff.row(0), [1.5, 900.25, -12.5, 0])
        XCTAssertEqual(try tiff.row(2), [8, 9, 10, 11])
    }

    // MARK: What it will not read

    func testSomethingThatIsNotATIFFIsRefusedByName() throws {
        let url = directory.appendingPathComponent("nope.tif")
        try FileTools.write(Data("this is not a tiff at all, not even close".utf8), to: url)
        XCTAssertThrowsError(try GeoTIFF(contentsOf: url)) { error in
            XCTAssertEqual("\(error)", "not a TIFF file")
        }
        try FileTools.write(Data([0x49, 0x49]), to: url)  // right mark, nothing behind it
        XCTAssertThrowsError(try GeoTIFF(contentsOf: url))
    }

    func testBigTIFFIsRefusedAsBigTIFFRatherThanAsRubbish() throws {
        var fixture = Fixture()
        fixture.samples = ramp(4, 3)
        fixture.magic = 43
        XCTAssertThrowsError(try GeoTIFF(contentsOf: try write(fixture))) { error in
            XCTAssertEqual("\(error)", "BigTIFF is not supported")
        }
    }

    func testAFileWithMoreThanOneBandIsRefused() throws {
        // 3 bands read as 1 would be mixed.
        var fixture = Fixture()
        fixture.samples = ramp(4, 3)
        fixture.bands = 3
        XCTAssertThrowsError(try GeoTIFF(contentsOf: try write(fixture))) { error in
            XCTAssertTrue("\(error)".contains("more than one band"), "\(error)")
        }
    }

    func testAnUnreadableSampleWidthIsRefusedRatherThanGuessedAt() throws {
        var fixture = Fixture()
        fixture.samples = ramp(4, 3)
        fixture.bits = 8
        XCTAssertThrowsError(try GeoTIFF(contentsOf: try write(fixture))) { error in
            XCTAssertTrue("\(error)".contains("8 bits"), "\(error)")
        }
    }

    func testAFileMissingItsPlaceOnEarthIsRefused() throws {
        // Without the tiepoint the place is not known.
        var fixture = Fixture()
        fixture.samples = ramp(4, 3)
        fixture.placed = false
        XCTAssertThrowsError(try GeoTIFF(contentsOf: try write(fixture))) { error in
            XCTAssertTrue("\(error)".contains("geo-referencing"), "\(error)")
        }
    }

    /// They would be read as something else.
    func testWhatIsNotKnownIsRefused() throws {
        for (bits, format, predictor, said) in [
            (32, 4, 1, "sample format 4"), (32, 3, 9, "predictor 9"), (16, 3, 1, "16-bit floating-point samples"),
            (16, 2, 3, "floating-point predictor with integer samples")
        ] {
            var fixture = Fixture()
            fixture.samples = ramp(4, 3)
            fixture.bits = bits
            fixture.format = format
            fixture.predictor = predictor
            XCTAssertThrowsError(try GeoTIFF(contentsOf: try write(fixture))) {
                XCTAssertEqual("\($0)", "unsupported GeoTIFF: \(said)")
            }
        }
    }

    func testAnUnsignedSampleIsNotNegative() throws {
        var fixture = Fixture()
        fixture.samples = [-1, 1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 11]
        fixture.format = 1
        XCTAssertEqual(try GeoTIFF(contentsOf: try write(fixture)).row(0), [65535, 1, 2, 3])
    }
}
