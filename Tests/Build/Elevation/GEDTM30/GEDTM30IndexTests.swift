import XCTest

@testable import kmap

final class GEDTM30IndexTests: XCTestCase {
    func testTheLayoutIsReadWithoutTheTilesOrTheirIndex() async throws {
        let file = GEDTMFile(GEDTMFixture.file())
        let layout = try await GEDTM30Index(file).layout
        XCTAssertEqual(layout.width, 4096)
        XCTAssertEqual(layout.tilesAcross, 4)
        XCTAssertEqual(layout.tileCount, 16)
        XCTAssertEqual(layout.tileOffsets.entrySize, 8)
        XCTAssertEqual(layout.tileSizes.entrySize, 4)
        XCTAssertEqual(layout.firstLon, 10, accuracy: 1e-9, "the centre of the pixel")
        XCTAssertEqual(layout.nodata, GEDTMFixture.nodata)
        XCTAssertFalse(file.asked.contains { (16..<layout.tileOffsets.offset).contains($0.offset) }, "tiles")
        XCTAssertFalse(file.asked.contains { $0.offset == layout.tileOffsets.offset }, "their index")
    }

    func testANodeIsAPixel() async throws {
        let layout = try await GEDTM30Index(GEDTMFile(GEDTMFixture.file())).layout
        XCTAssertTrue(try layout.corner(of: cell(44, 10)) == (2, 0))
    }

    func testTheTiepointOfARasterOfPointsIsACentre() async throws {
        let layout = try await GEDTM30Index(GEDTMFile(GEDTMFixture.file(isArea: false))).layout
        XCTAssertEqual(layout.firstLon, 10, accuracy: 1e-9)
    }

    func testATilePastAnyFileIsRefused() async throws {
        let index = try await GEDTM30Index(GEDTMFile(GEDTMFixture.file(firstOffset: 1 << 62)))
        do {
            _ = try await index.spans(of: [0])
            XCTFail("an offset past any file")
        } catch is GEDTM30Trouble {}
    }

    func testACellHasTheTilesUnderIt() async throws {
        let layout = try await GEDTM30Index(GEDTMFile(GEDTMFixture.file())).layout
        XCTAssertEqual(try layout.tiles(under: cell(44, 10)), Array(0..<16))
        XCTAssertEqual(try layout.tiles(under: cell(-30, 140)), [], "off the raster")
        XCTAssertEqual(try layout.tiles(under: cell(43, 10)), [], "cut by its south edge")
    }

    /// Its last row is the last of the raster, and then past it.
    func testACellMayEndWithTheRaster() async throws {
        let left = 4 * GEDTMFixture.tile - HGTGrid.oneArcSecond.side
        for (north, isWhole) in [(left, true), (left + 1, false)] {
            let layout = try await GEDTM30Index(GEDTMFile(GEDTMFixture.file(north: Double(north)))).layout
            XCTAssertEqual(try layout.tiles(under: cell(44, 10)).isEmpty, !isWhole, "\(north)")
        }
    }

    func testARasterOffTheArcSecondGridIsRefused() async throws {
        for (north, east) in [(2.5, 0), (2, -0.5), (2.02, 0)] as [(Double, Double)] {
            let layout = try await GEDTM30Index(GEDTMFile(GEDTMFixture.file(north: north, east: east))).layout
            XCTAssertThrowsError(try layout.tiles(under: cell(44, 10)), "\(north) \(east)") {
                guard case GEDTM30Trouble.unsupported = $0 else { return XCTFail("\($0)") }
            }
        }
    }

    func testEntriesNearbyAreReadTogether() {
        XCTAssertEqual(GEDTM30Index.runs(of: [500, 1, 3, 2, 100]), [[1, 2, 3], [100], [500]])
        XCTAssertEqual(GEDTM30Index.runs(of: [0, GEDTM30Index.nearby]), [[0, 64]])
    }

    func testOnlyTheEntriesAskedForAreRead() async throws {
        let file = GEDTMFile(GEDTMFixture.file()), index = try await GEDTM30Index(file), before = file.asked.count
        let spans = try await index.spans(of: [2, 99])
        XCTAssertEqual(Set(spans.keys), [2], "there is no tile 99")
        XCTAssertEqual(file.asked.dropFirst(before).map(\.count).sorted(), [4, 8])
    }

    /// A damaged range is not to be served again.
    func testAFailureForgetsWhatWasRead() async throws {
        let file = GEDTMFile(Data(count: 100))
        do {
            _ = try await GEDTM30Index(file)
            XCTFail("no TIFF, and no failure")
        } catch GEDTM30Trouble.notTIFF {}
        XCTAssertEqual(file.forgotten, 1)
    }

    // MARK: Damage

    /// - Parameters:
    ///   - sizes: of the tiles, where not as many as their places.
    ///   - tie: the pixel at `lon` and 47 N.
    ///   - keys: numbers in the geo keys.
    private func layout(
        side: Int,
        tile: Int,
        tiles: Int,
        sizes: Int? = nil,
        lon: Double = 30,
        tie: Double = 0.5,
        keys: Int = 4
    ) async throws -> GEDTM30Layout {
        let file = TIFFBuilder.file { at in
            [
                TIFFBuilder.long(.imageWidth, [side]), TIFFBuilder.long(.imageLength, [side]),
                TIFFBuilder.short(.bitsPerSample, 32), TIFFBuilder.short(.compression, 8),
                TIFFBuilder.short(.sampleFormat, 3), TIFFBuilder.short(.tileWidth, tile),
                TIFFBuilder.short(.tileLength, tile),
                TIFFBuilder.long(.tileOffsets, Array(repeating: at, count: tiles)),
                TIFFBuilder.long(.tileByteCounts, Array(repeating: 0, count: sizes ?? tiles)),
                TIFFBuilder.double(.modelPixelScale, [1.0 / 3600, 1.0 / 3600, 0]),
                TIFFBuilder.double(.modelTiepoint, [tie, tie, 0, lon, 47, 0]),
                TIFFBuilder.short(.geoKeyDirectory, [1, 1, 0, 0] + Array(repeating: 0, count: keys - 4))
            ]
        }
        return try await GEDTM30Index(GEDTMFile(file)).layout
    }

    func testAGridOrAPlacePastTheGlobeIsRefused() async throws {
        let sane = try await layout(side: 4, tile: 2, tiles: 4)
        XCTAssertEqual(sane.width, 4)
        for sizes in [3, 5] {
            do {
                _ = try await layout(side: 4, tile: 2, tiles: 4, sizes: sizes)
                XCTFail("\(sizes) sizes of 4 tiles")
            } catch GEDTM30Trouble.unsupported {}
        }
        for (side, tile, tiles, lon) in [(0xFFFF_FFFF, 1, 2, 30), (4, 2, 4, 1e300)] {
            do {
                _ = try await layout(side: side, tile: tile, tiles: tiles, lon: lon)
                XCTFail("\(side), \(lon)")
            } catch GEDTM30Trouble.unsupported {}
        }
    }

    func testTheTiepointMayBeOfAnyPixel() async throws {
        let first = try await layout(side: 4, tile: 2, tiles: 4),
            third = try await layout(side: 4, tile: 2, tiles: 4, tie: 2.5)
        XCTAssertEqual([first.firstLon, first.firstLat], [30, 47])
        XCTAssertEqual(third.firstLon, 30 - 2.0 / 3600, accuracy: 1e-9)
        XCTAssertEqual(third.firstLat, 47 + 2.0 / 3600, accuracy: 1e-9)
    }

    /// Read whole, it may be of any length.
    func testAValueLongerThanAnyIsRefused() async throws {
        _ = try await layout(side: 4, tile: 2, tiles: 4, keys: 65536)
        do {
            _ = try await layout(side: 4, tile: 2, tiles: 4, keys: 65537)
            XCTFail("65537 numbers")
        } catch GEDTM30Trouble.notTIFF {}
    }
}
