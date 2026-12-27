import XCTest

@testable import kmap

final class HGTConversionTests: MosaicTestCase {
    private var out: URL { folder.appendingPathComponent("out.hgt") }

    /// The heights at the given nodes, row and column.
    private func heights(_ grid: HGTGrid = .oneArcSecond, _ nodes: (Int, Int)...) throws -> [Int16] {
        let data = try Data(contentsOf: out)
        XCTAssertEqual(data.count, grid.bytes)
        return nodes.map { row, column in
            let at = (row * grid.side + column) * 2
            return Int16(bitPattern: UInt16(data[at]) << 8 | UInt16(data[at + 1]))
        }
    }

    func testTheTileIsBigEndianFromTheNorthWestCorner() throws {
        let raster = try raster(cell(44, 33), width: 8, height: 3600) { row, column in Float(row + column) }
        let written = try HGTConversion(mosaic: mosaic(raster)).write(cell(44, 33), to: out)
        XCTAssertEqual(written, 3600 * 8)
        XCTAssertEqual(try heights(.oneArcSecond, (0, 0), (0, 7), (5, 2), (300, 1)), [0, 7, 7, 301])
        XCTAssertEqual(try heights(.oneArcSecond, (0, 3000)), [0], "past the samples")
    }

    func testASampleThatIsNoNumberIsAHole() throws {
        let raster = try raster(cell(44, 33), height: 3600) { row, column in
            switch (row, column) {
            case (1, 1): .nan
            case (2, 2): .infinity
            default: Float(row + column + 1)
            }
        }
        try HGTConversion(mosaic: mosaic(raster)).write(cell(44, 33), to: out)
        XCTAssertEqual(try heights(.oneArcSecond, (0, 0), (1, 1), (2, 2), (3, 0)), [1, 0, 0, 4])
    }

    /// As gdal_translate rounds.
    func testHalvesAreRoundedAwayFromZero() throws {
        let values: [Float] = [0.5, 1.5, -0.5, -3.5, 2.4, 2.6, -2.4, -2.6, -430]
        let raster = try raster(cell(44, 33), width: values.count, height: 3600) { $0 == 0 ? values[$1] : 0 }
        try HGTConversion(mosaic: mosaic(raster)).write(cell(44, 33), to: out)
        XCTAssertEqual(
            try values.indices.flatMap { try heights(.oneArcSecond, (0, $0)) },
            [1, 2, -1, -4, 2, 3, -2, -3, -430]
        )
    }

    /// A tile of zeros would be drawn as a degree of sea.
    func testACellNothingCoversIsRefused() {
        XCTAssertThrowsError(try HGTConversion(mosaic: mosaic()).write(cell(44, 33), to: out)) {
            XCTAssertEqual("\($0)", "no elevation data covering N44E033")
        }
        XCTAssertFalse(FileTools.exists(out))
    }

    /// It would have only the edges of its neighbours.
    func testACellWithoutARasterOfItsOwnIsRefused() throws {
        let below = try raster(cell(43, 33)) { _, _ in 900 }
        XCTAssertThrowsError(try HGTConversion(mosaic: mosaic(below)).write(cell(44, 33), to: out)) {
            XCTAssertEqual("\($0)", "no elevation data covering N44E033")
        }
        XCTAssertFalse(FileTools.exists(out))
    }

    /// As above, with a raster of nodata alone.
    func testACellWithoutAHeightOfItsOwnIsRefused() throws {
        let here = try raster(cell(44, 33), width: 3600, height: 3600) { _, _ in .nan }
        let east = try wholeRaster(cell(44, 34), of: 0x44)
        XCTAssertThrowsError(try HGTConversion(mosaic: mosaic(here, east)).write(cell(44, 33), to: out)) {
            XCTAssertEqual("\($0)", "no elevation data covering N44E033")
        }
        XCTAssertFalse(FileTools.exists(out))
    }

    func testACellWhoseRasterDoesNotOpenIsRefused() throws {
        let broken = folder.appendingPathComponent("N44E033.tif")
        try FileTools.write("<html>not a tiff</html>", to: broken)
        let below = try raster(cell(43, 33)) { _, _ in 900 }
        XCTAssertThrowsError(try HGTConversion(mosaic: mosaic(broken, below)).write(cell(44, 33), to: out)) {
            XCTAssertEqual("\($0)", "not a TIFF file")
        }
        XCTAssertFalse(FileTools.exists(out))
    }

    /// 0 in its place would be a sea in the cache for good.
    func testACellWhoseRasterDoesNotDecodeIsRefused() throws {
        let broken = try wholeRaster(cell(44, 33), of: 0x43, broken: 3)
        XCTAssertThrowsError(try HGTConversion(mosaic: mosaic(broken)).write(cell(44, 33), to: out)) {
            XCTAssertEqual("\($0)", "the file ends in the middle of a tile")
        }
        XCTAssertFalse(FileTools.exists(out))
    }

    func testANeighbourThatDoesNotDecodeOnlyLendsNoEdge() throws {
        let here = try wholeRaster(cell(44, 33), of: 0x43), east = try wholeRaster(cell(44, 34), of: 0x44, broken: 1)
        let mosaic = mosaic(here, east)
        try HGTConversion(mosaic: mosaic).write(cell(44, 33), to: out)
        XCTAssertEqual(try heights(.oneArcSecond, (0, 3600), (899, 3600), (900, 3600), (900, 3599)), [785, 785, 0, 195])
        XCTAssertNotNil(mosaic.failure(cell(44, 34)))
    }

    func testTheEastEdgeOf179IsAcross180() throws {
        let here = try wholeRaster(cell(44, 179), of: 0x43), across = try wholeRaster(cell(44, -180), of: 0x44)
        try HGTConversion(mosaic: mosaic(here, across)).write(cell(44, 179), to: out)
        XCTAssertEqual(try heights(.oneArcSecond, (0, 3599), (0, 3600), (3599, 3600)), [195, 785, 785])
    }

    /// A sample each half a degree, of as many metres as half degrees of longitude.
    func testARasterOfTheGlobeHasEveryCell() throws {
        var globe = TIFFFixture(width: 720, height: 180)
        globe.samples = (0..<180 * 720).map { Float($0 % 720 - 360) }
        (globe.origin, globe.step) = ((lon: -180, lat: 90), 0.5)
        for lon in [-180, -10, 10, 170, 179] {
            let raster = try TIFFFixture.write(globe, into: folder, as: cell(44, lon).name + ".tif")
            try HGTConversion(mosaic: mosaic(raster), grid: .threeArcSeconds).write(cell(44, lon), to: out)
            let found = try heights(.threeArcSeconds, (0, 0), (300, 600), (0, 1200))
            XCTAssertEqual(found, [2 * lon, 2 * lon + 1, lon == 179 ? -360 : 2 * lon + 2].map(Int16.init))
        }
    }

    /// The same meridian is written both ways.
    func testARasterMayBeAWholeTurnAway() throws {
        for (cell, lon) in [(cell(44, -180), 180.0), (cell(44, 179), -181)] {
            var turned = TIFFFixture(width: 2, height: 2)
            turned.samples = [100, 200, 100, 200]
            (turned.origin, turned.step) = ((lon: lon, lat: 45), 1)
            let raster = try TIFFFixture.write(turned, into: folder, as: cell.name + ".tif")
            try HGTConversion(mosaic: mosaic(raster)).write(cell, to: out)
            XCTAssertEqual(try heights(.oneArcSecond, (0, 0), (0, 1800), (1800, 3600)), [100, 150, 200])
        }
    }

    // MARK: 3 arc-seconds

    private func write3(_ cell: DegreeCell, _ rasters: URL...) throws {
        let mosaic = ElevationMosaic { cell in rasters.first { $0.lastPathComponent == "\(cell.name).tif" } }
        try HGTConversion(mosaic: mosaic, grid: .threeArcSeconds).write(cell, to: out)
    }

    /// GLO-90, whose longitude step grows to the north.
    private func raster3(
        _ cell: DegreeCell,
        lonStep: Double = 3,
        width: Int = 8,
        _ heights: (_ row: Int, _ column: Int) -> Float
    ) throws -> URL {
        try raster(cell, width: width, height: 8, lonStep: lonStep, latStep: 3, heights)
    }

    func testANodeOf3ArcSecondsIsASampleOfThem() throws {
        try write3(cell(44, 33), try raster3(cell(44, 33)) { row, column in Float(row * 100 + column + 7) })
        XCTAssertEqual(try heights(.threeArcSeconds, (0, 0), (3, 5), (7, 2)), [7, 312, 709])
    }

    func testNodesBetweenSamplesOf4AndAHalfArcSecondsAreThirds() throws {
        let raster = try raster3(cell(55, 37), lonStep: 4.5) { row, column in Float(30 + column * 30 + row * 1000) }
        try write3(cell(55, 37), raster)
        XCTAssertEqual(try heights(.threeArcSeconds, (0, 0), (0, 1), (0, 2), (0, 3), (1, 0)), [30, 50, 70, 90, 1030])
    }

    func testNodesBetweenSamplesOf6ArcSecondsAreHalves() throws {
        let raster = try raster3(cell(62, -7), lonStep: 6) { row, column in Float(100 + column * 11 + row * 1000) }
        try write3(cell(62, -7), raster)
        XCTAssertEqual(try heights(.threeArcSeconds, (0, 0), (0, 1), (0, 2)), [100, 106, 111], "105.5 rounds up")
    }

    func testTheEastEdgeIsOfTheNeighbour() throws {
        let west = try raster3(cell(44, 33), width: 1200) { _, _ in 5 }
        try write3(cell(44, 33), west, try raster3(cell(44, 34)) { _, _ in 9 })
        XCTAssertEqual(try heights(.threeArcSeconds, (0, 1199), (0, 1200)), [5, 9])
    }

    /// Its samples are in other columns.
    func testARowDoesNotGoOnInARasterOfAnotherStep() throws {
        let west = try raster3(cell(55, 33), lonStep: 6, width: 600) { _, _ in 5 }
        try write3(cell(55, 33), west, try raster3(cell(55, 34), lonStep: 6) { _, _ in 9 })
        XCTAssertEqual(try heights(.threeArcSeconds, (0, 1198), (0, 1199)), [5, 7])
        try write3(cell(55, 33), west, try raster3(cell(55, 34)) { _, _ in 9 })
        XCTAssertEqual(try heights(.threeArcSeconds, (0, 1198), (0, 1199)), [5, 0])
    }

    // MARK: Where the longitude step changes

    /// The south edge is read from the denser raster.
    func testTheSouthEdgeOf50IsOfTheRasterBelow() throws {
        let north = try raster3(cell(50, 37), lonStep: 4.5) { _, _ in 1 }
        let south = try raster3(cell(49, 37)) { row, column in row == 0 ? Float(500 + column) : 2 }
        try write3(cell(50, 37), north, south)
        XCTAssertEqual(try heights(.threeArcSeconds, (1200, 0), (1200, 3), (1, 0)), [500, 503, 1])
    }

    func testTheSouthEdgeOf60IsOfTheRasterBelow() throws {
        let north = try raster3(cell(60, 25), lonStep: 6) { _, _ in 1 }
        let south = try raster3(cell(59, 25), lonStep: 4.5) { row, column in row == 0 ? Float(600 + column * 9) : 2 }
        try write3(cell(60, 25), north, south)
        XCTAssertEqual(
            try heights(.threeArcSeconds, (1200, 0), (1200, 1), (1200, 2), (1200, 3)),
            [600, 606, 612, 618]
        )
    }

    func testTheSouthEdgeOf50At1ArcSecondIsOfTheRasterBelow() throws {
        let north = try raster(cell(50, 37), width: 8, height: 8, lonStep: 1.5) { _, _ in 1 }
        let south = try raster(cell(49, 37), width: 8, height: 8) { row, column in row == 0 ? Float(700 + column) : 2 }
        try HGTConversion(mosaic: mosaic(north, south)).write(cell(50, 37), to: out)
        XCTAssertEqual(try heights(.oneArcSecond, (3600, 0), (3600, 5), (1, 0)), [700, 705, 1])
    }
}
