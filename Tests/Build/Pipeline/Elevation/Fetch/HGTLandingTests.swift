import XCTest

@testable import kmap

final class HGTLandingTests: MosaicTestCase {
    private func landing(_ grid: HGTGrid, _ steps: LongitudeSteps = .copernicus) -> HGTLanding {
        HGTLanding(log: Log(), seams: HGTSeams(directory: folder, grid: grid, steps: steps))
    }

    private func land(_ cell: DegreeCell, _ rasters: URL...) throws -> URL {
        let mosaic = ElevationMosaic { cell in rasters.first { $0.lastPathComponent == "\(cell.name).tif" } }
        let hgt = folder.appendingPathComponent(cell.tileName)
        try landing(.oneArcSecond).land(cell, from: mosaic)
        return hgt
    }

    func testACellAnotherKmapConvertedMeanwhileIsKept() throws {
        let theirs = Data(repeating: 7, count: HGTGrid.oneArcSecond.bytes)
        try FileTools.write(theirs, to: folder.appendingPathComponent("N44E034.hgt"))
        XCTAssertEqual(try Data(contentsOf: try land(cell(44, 34))), theirs)
    }

    /// mkgmap reads a short file as a wall of zeroes.
    func testATileCutShortIsMadeAgain() throws {
        try FileTools.write(Data("cut".utf8), to: folder.appendingPathComponent("N44E034.hgt"))
        let made = try land(cell(44, 34), try wholeRaster(cell(44, 34), of: 0x43))
        XCTAssertEqual(FileTools.size(of: made), Int64(HGTGrid.oneArcSecond.bytes))
    }

    func testAFolderInThePlaceOfATileStays() throws {
        let inside = folder.appendingPathComponent("N44E034.hgt/mine.txt")
        Paths.ensure(inside.deletingLastPathComponent())
        try FileTools.write("mine", to: inside)
        XCTAssertThrowsError(try land(cell(44, 34), try wholeRaster(cell(44, 34), of: 0x43)))
        XCTAssertTrue(FileTools.exists(inside))
    }

    /// Another kmap has the folder, and lands the cell first.
    func testALandingWaitsForTheFolder() throws {
        let raster = try raster3(west) { _, _ in 50 }, file = folder.appendingPathComponent(west.tileName)
        let theirs = Data(repeating: 7, count: HGTGrid.threeArcSeconds.bytes),
            landed = expectation(description: "landed")
        try HGTFolderLock.holding(folder) {
            Thread.detachNewThread { [self] in
                try? land3(west, raster)
                landed.fulfill()
            }
            // Until its tile is made and only the move is left.
            let deadline = Date().addingTimeInterval(30)
            while FileTools.contents(of: folder, extension: "part").isEmpty, Date() < deadline {
                Thread.sleep(forTimeInterval: 0.005)
            }
            Thread.sleep(forTimeInterval: 0.1)
            XCTAssertFalse(FileTools.exists(file))
            try FileTools.write(theirs, to: file)
        }
        wait(for: [landed], timeout: 10)
        XCTAssertEqual(try Data(contentsOf: file), theirs)
    }

    /// Whichever lands first, and with samples of 1.5 arc-seconds.
    func testTheTilesOfTwoBuildsMeet() throws {
        let west = cell(55, 33), east = cell(55, 34)
        for order in [[west, east], [east, west]] {
            for cell in [west, east] { FileTools.removeIfPresent(folder.appendingPathComponent(cell.tileName)) }
            for cell in order {
                _ = try land(cell, try wholeRaster(cell, of: cell == west ? 0x43 : 0x44, lonStep: 1.5))
            }
            let hgt = folder.appendingPathComponent(west.tileName)
            XCTAssertEqual(
                try [3598, 3599, 3600].map { try HGTFixture.sample(hgt, 100, $0) },
                [195, 490, 785],
                "the node between is in line"
            )
            XCTAssertEqual(try HGTFixture.sample(hgt, 3600, 100), 195)
        }
        XCTAssertEqual(FileTools.contents(of: folder, extension: "part"), [])
    }

    // MARK: 3 arc-seconds, in builds of their own

    private let west = cell(44, 33), east = cell(44, 34)

    private func raster3(
        _ cell: DegreeCell,
        width: Int = 1200,
        height: Int = 1200,
        lonStep: Double = 3,
        _ heights: (_ row: Int, _ column: Int) -> Float
    ) throws -> URL {
        try raster(cell, width: width, height: height, lonStep: lonStep, latStep: 3, heights)
    }

    private func land3(_ cell: DegreeCell, _ rasters: URL...) throws {
        let mosaic = ElevationMosaic { cell in rasters.first { $0.lastPathComponent == "\(cell.name).tif" } }
        try landing(.threeArcSeconds).land(cell, from: mosaic)
    }

    private func heights(_ cell: DegreeCell, _ nodes: (Int, Int)...) throws -> [Int16] {
        let tile = [UInt8](try Data(contentsOf: folder.appendingPathComponent(cell.tileName)))
        return nodes.map { row, column in
            let at = (row * HGTGrid.threeArcSeconds.side + column) * 2
            return Int16(bitPattern: UInt16(tile[at]) << 8 | UInt16(tile[at + 1]))
        }
    }

    private func clear() {
        for tile in FileTools.contents(of: folder, extension: "hgt") { FileTools.removeIfPresent(tile) }
    }

    func testTheSeaOfANeighbourIsTheEdgeInAnyOrder() throws {
        let land = try raster3(west) { _, _ in 50 }, sea = try raster3(east) { _, column in column == 0 ? 0 : 7 }
        try land3(west, land)
        try land3(east, sea)
        XCTAssertEqual(try heights(west, (10, 1199), (10, 1200)), [50, 0])
        clear()
        try land3(east, sea)
        try land3(west, land)
        XCTAssertEqual(try heights(west, (10, 1199), (10, 1200)), [50, 0])
    }

    /// The tile of the neighbour has 0 there, and 2 heights of 1 node would be a gap.
    func testAHoleOfANeighbourIsAHoleOfTheEdgeInAnyOrder() throws {
        let land = try raster3(west) { _, _ in 50 }, holed = try raster3(east) { row, _ in row > 5 ? .nan : 60 }
        for order in [[west, east], [east, west]] {
            clear()
            for cell in order { try land3(cell, cell == west ? land : holed) }
            XCTAssertEqual(try heights(west, (5, 1200), (6, 1200), (900, 1200)), [60, 0, 0])
        }
    }

    /// Of 4 cells, that to the south-east has the sample.
    func testTheCornerIsOfTheLastToLandToo() throws {
        let south = cell(43, 33), last = cell(43, 34)
        let rasters = try [(west, 50), (east, 60), (south, 70)].map { cell, height in
            try raster3(cell) { _, _ in Float(height) }
        }
        for cell in [west, east, south] { try land3(cell, rasters[0], rasters[1], rasters[2]) }
        try land3(last, try raster3(last) { _, _ in 333 })
        XCTAssertEqual(
            try heights(west, (1200, 1200)) + heights(east, (1200, 0)) + heights(south, (0, 1200)),
            [333, 333, 333]
        )
        clear()
        try land3(east, rasters[1], try raster3(last) { _, _ in 333 })
        try land3(west, rasters[0])
        XCTAssertEqual(try heights(west, (1200, 1200)) + heights(east, (1200, 0)), [333, 333])
    }

    /// As in 1 build.
    func testAcrossAWideStepTheHeightsAreInLine() throws {
        let west = cell(83, 33), east = cell(83, 34)
        let low = try raster3(west, width: 240, lonStep: 15) { _, _ in 50 }
        let high = try raster3(east, width: 240, lonStep: 15) { _, _ in 550 }
        for order in [[west, east], [east, west]] {
            clear()
            for cell in order { try land3(cell, cell == west ? low : high) }
            XCTAssertEqual(
                try heights(west, (5, 1195), (5, 1196), (5, 1197), (5, 1198), (5, 1199), (5, 1200)),
                [50, 150, 250, 350, 450, 550]
            )
        }
    }

    /// The first build found the raster of the neighbour damaged in the middle.
    func testAnEdgeHalfFromADamagedRasterIsMadeWhole() throws {
        let tile = try land(west, try wholeRaster(west, of: 0x43), try wholeRaster(east, of: 0x44, broken: 2))
        let rows = [100, 1700, 1900, 3000]
        XCTAssertEqual(try rows.map { try HGTFixture.sample(tile, $0, 3600) }, [785, 785, 195, 195])
        _ = try land(east, try wholeRaster(east, of: 0x44))
        XCTAssertEqual(try rows.map { try HGTFixture.sample(tile, $0, 3600) }, [785, 785, 785, 785])
    }

    /// 0 along an edge, as older versions of kmap left it.
    func testAnOldTileGetsItsEdgeFromTheNewOne() throws {
        try land3(west, try raster3(west) { _, _ in 50 })
        let file = folder.appendingPathComponent(west.tileName), side = HGTGrid.threeArcSeconds.side
        var bytes = [UInt8](try Data(contentsOf: file))
        for row in 0..<side { bytes[(row * side + side - 1) * 2 + 1] = 0 }
        try FileTools.write(Data(bytes), to: file)
        try land3(east, try raster3(east) { _, _ in 60 })
        XCTAssertEqual(try heights(west, (0, 1200), (700, 1200)), [60, 60])
    }

    // MARK: Any order

    /// A sample every 2 minutes.
    private let coarse = HGTGrid(step: 120)

    /// 4 tiles round a corner, on each side of the latitudes where the step changes.
    func testTheTilesAgreeWhateverTheOrder() throws {
        for (north, lon) in [(44, 33), (50, 33), (55, 33), (60, -1), (70, 179), (80, 33), (85, 33), (87, 33), (-51, 33)]
        {
            let west = cell(north, lon), south = west.offset(north: -1, east: 0)
            let cells = [west, west.offset(north: 0, east: 1), south, south.offset(north: 0, east: 1)]
            var rasters: [DegreeCell: URL] = [:]
            for (index, cell) in cells.enumerated() {
                let lat = cell.lat < 0 ? -cell.lat - 1 : cell.lat
                let width = lat >= 85 ? 3 : lat >= 80 ? 6 : lat >= 70 ? 10 : lat >= 60 ? 15 : lat >= 50 ? 20 : 30
                rasters[cell] = try raster(cell, width: width, height: 30, lonStep: 3600 / Double(width), latStep: 120)
                {
                    Float((($0 * 31 + $1 * 17 + index * 7) * 97) % 800 + 100)
                }
            }
            let whole = try landed([cells], rasters)
            XCTAssertEqual(seamsApart(whole), 0, "\(north): at once")
            for order in orders(cells) {
                for groups in [order.map { [$0] }, [Array(order[..<2]), Array(order[2...])]] {
                    let tiles = try landed(groups, rasters)
                    XCTAssertEqual(seamsApart(tiles), 0, "\(north): \(groups)")
                    // Past its last samples a tile of a build of its own goes by whole metres.
                    let lines = cells.map(LongitudeSteps.copernicus.linesPastTheSamples).max() ?? 0, side = coarse.side
                    let sampled = (0..<side * side).filter { $0 % side < side - lines }
                    XCTAssertEqual(
                        sampled.map { tiles[west]?[$0] },
                        sampled.map { whole[west]?[$0] },
                        "\(north): \(groups)"
                    )
                }
            }
        }
    }

    private func orders(_ cells: [DegreeCell]) -> [[DegreeCell]] {
        guard cells.count > 1 else { return [cells] }
        return cells.flatMap { first in orders(cells.filter { $0 != first }).map { [first] + $0 } }
    }

    /// - Parameter builds: the cells of each. A build has only its own rasters.
    private func landed(_ builds: [[DegreeCell]], _ rasters: [DegreeCell: URL]) throws -> [DegreeCell: [Int]] {
        clear()
        for cells in builds {
            let mosaic = ElevationMosaic(converting: cells) { cells.contains($0) ? rasters[$0] : nil }
            for cell in cells {
                try landing(coarse).land(cell, from: mosaic)
            }
        }
        var tiles: [DegreeCell: [Int]] = [:]
        for cell in builds.joined() {
            let tile = try XCTUnwrap(HGTTile(folder.appendingPathComponent(cell.tileName), coarse))
            tiles[cell] = (0..<coarse.side * coarse.side).map {
                Int(Int16(bitPattern: UInt16(bigEndian: tile.sample($0))))
            }
        }
        return tiles
    }

    /// How many common nodes have 2 heights.
    private func seamsApart(_ tiles: [DegreeCell: [Int]]) -> Int {
        let side = coarse.side, last = side - 1
        var apart = 0
        for (cell, tile) in tiles {
            if let east = tiles[cell.offset(north: 0, east: 1)] {
                apart += (0..<side).filter { tile[$0 * side + last] != east[$0 * side] }.count
            }
            if let south = tiles[cell.offset(north: -1, east: 0)] {
                apart += (0..<side).filter { tile[last * side + $0] != south[$0] }.count
            }
            if let corner = tiles[cell.offset(north: -1, east: 1)], corner[0] != tile[side * side - 1] { apart += 1 }
            if let corner = tiles[cell.offset(north: 1, east: 1)], corner[last * side] != tile[last] { apart += 1 }
        }
        return apart
    }
}
