import XCTest

@testable import kmap

final class HGTSeamsTests: XCTestCase {
    /// A sample every 12 minutes.
    private let grid = HGTGrid(step: 720)
    private let last = 5
    private let here = cell(44, 34)
    private var folder = URL(fileURLWithPath: "/")

    override func setUpWithError() throws { folder = try scratchFolder() }

    private var seams: HGTSeams { seams(.copernicus) }

    private func seams(_ steps: LongitudeSteps) -> HGTSeams {
        HGTSeams(directory: folder, grid: grid, steps: steps)
    }

    private func tile(_ height: (_ row: Int, _ column: Int) -> Int16) -> HGTTile {
        var tile = HGTTile(grid)
        for node in 0..<grid.side * grid.side {
            tile.set(node, UInt16(bitPattern: height(node / grid.side, node % grid.side)).bigEndian)
        }
        return tile
    }

    private func plant(_ cell: DegreeCell, _ height: (_ row: Int, _ column: Int) -> Int16) throws {
        try FileTools.write(Data(tile(height).bytes), to: folder.appendingPathComponent(cell.tileName))
    }

    private func height(_ tile: HGTTile, _ row: Int, _ column: Int) -> Int16 {
        Int16(bitPattern: UInt16(bigEndian: tile.sample(row * grid.side + column)))
    }

    private func height(_ cell: DegreeCell, _ row: Int, _ column: Int) throws -> Int16 {
        height(try XCTUnwrap(HGTTile(folder.appendingPathComponent(cell.tileName), grid)), row, column)
    }

    private func share(_ cell: DegreeCell) throws -> (changed: [DegreeCell], failed: [DegreeCell]) {
        try seams.share(XCTUnwrap(HGTTile(folder.appendingPathComponent(cell.tileName), grid)), of: cell)
    }

    private func settle(_ cells: [DegreeCell]) throws -> (changed: [DegreeCell], failed: [DegreeCell]) {
        try seams.settle(cells, of: cells)
    }

    func testATileTakesTheFirstSamplesOfItsNeighbours() throws {
        try plant(cell(44, 35)) { row, column in Int16(column == 0 ? 100 + row : 1) }
        try plant(cell(43, 34)) { row, column in Int16(row == 0 ? 200 + column : 2) }
        try plant(cell(43, 35)) { _, _ in 300 }
        var made = tile { _, _ in 7 }
        _ = seams.join(&made, of: here, lines: 1)
        XCTAssertEqual((0...last).map { height(made, $0, last) }, [100, 101, 102, 103, 104, 300])
        XCTAssertEqual((0...last).map { height(made, last, $0) }, [200, 201, 202, 203, 204, 300])
        XCTAssertEqual(height(made, 0, 0), 7)
    }

    /// The cell to the south-east has the sample of a corner, then the others in their order.
    func testACornerIsOfTheFirstTileThereIs() throws {
        let owners = [(cell(43, 35), 1), (cell(44, 35), 2), (cell(43, 34), 3)]
        for from in 0...owners.count {
            for file in FileTools.contents(of: folder) { FileTools.removeIfPresent(file) }
            for (cell, height) in owners[from...] { try plant(cell) { _, _ in Int16(height) } }
            var made = tile { _, _ in 7 }
            _ = seams.join(&made, of: here, lines: 1)
            XCTAssertEqual(height(made, last, last), [1, 2, 3, 7][from])
        }
        try plant(cell(45, 35)) { _, _ in 9 }
        var made = tile { _, _ in 7 }
        _ = seams.join(&made, of: here, lines: 1)
        XCTAssertEqual([height(made, 0, last), height(made, 1, last)], [9, 7], "the corner to the north-east")
    }

    func testTheNodesUpToTheLastSampleAreInLine() throws {
        try plant(cell(44, 35)) { row, _ in row == 2 ? 400 : 100 }
        var made = tile { _, _ in 100 }
        _ = seams.join(&made, of: here, lines: 3)
        XCTAssertEqual((0...last).map { height(made, 2, $0) }, [100, 100, 100, 200, 300, 400])
        XCTAssertEqual((0...last).map { height(made, 1, $0) }, [100, 100, 100, 100, 100, 100])
    }

    func testANewTileGivesItsSamplesToThoseAround() throws {
        let west = cell(44, 33), north = cell(45, 34), northWest = cell(45, 33), southWest = cell(43, 33)
        let around = [west, north, northWest, southWest, cell(44, 35), cell(43, 34)]
        for cell in around { try plant(cell) { _, _ in 5 } }
        try plant(here) { _, _ in 60 }
        XCTAssertEqual(Set(try share(here).changed), [west, north, northWest])
        XCTAssertEqual((0...last).map { try? height(west, $0, last) }, [60, 60, 60, 60, 60, 5], "south is of N43E034")
        XCTAssertEqual((0...last).map { try? height(north, last, $0) }, [60, 60, 60, 60, 60, 5], "and east of N44E035")
        XCTAssertEqual(try height(northWest, last, last), 60)
        XCTAssertEqual(try share(here).changed, [], "they agree now")
    }

    /// 0 along the edges, as older versions of kmap left them.
    func testAMapIsSettledWhole() throws {
        let cells = [here, cell(44, 35), cell(43, 34), cell(43, 35)]
        for (index, cell) in cells.enumerated() {
            try plant(cell) { row, column in row == last || column == last ? 0 : Int16(10 * (index + 1)) }
        }
        XCTAssertTrue(cells.allSatisfy(seams.isUnsettled))
        XCTAssertEqual(Set(try settle(cells).changed), Set(cells))
        XCTAssertFalse(cells.contains(where: seams.isUnsettled))
        XCTAssertEqual((0...last).map { try? height(here, $0, last) }, [20, 20, 20, 20, 20, 40])
        XCTAssertEqual((0...last).map { try? height(here, last, $0) }, [30, 30, 30, 30, 30, 40])
        XCTAssertEqual(try height(cell(43, 35), last, last), 40, "no tile has it: the last sample")
        XCTAssertEqual(try settle(cells).changed, [])
    }

    func testATileOfAnotherSizeIsNeitherReadNorChanged() throws {
        let other = folder.appendingPathComponent(cell(44, 35).tileName)
        try FileTools.write(Data(count: 10), to: other)
        try plant(here) { _, _ in 5 }
        XCTAssertEqual(try settle([here, cell(44, 35)]).changed, [])
        XCTAssertEqual(FileTools.size(of: other), 10)
    }

    func testTheNeighbourAcross180IsFound() throws {
        try plant(cell(10, -180)) { _, _ in 77 }
        var made = tile { _, _ in 7 }
        _ = seams.join(&made, of: cell(10, 179), lines: 1)
        XCTAssertEqual(height(made, 3, last), 77)
    }

    #if !os(Windows)
    /// As root every file can be written.
    func testATileThatCannotBeWrittenIsNamed() throws {
        try XCTSkipIf(getuid() == 0)
        try plant(here) { row, column in row == last || column == last ? 0 : 5 }
        try FileManager.default.setAttributes([.posixPermissions: 0o555], ofItemAtPath: folder.path)
        defer { try? FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: folder.path) }
        XCTAssertEqual(try settle([here]).failed, [here])
    }
    #endif

    #if os(macOS)
    /// The tiles on both sides change after it.
    func testATileThatCannotBeWrittenIsTriedOnce() throws {
        let cells = [here, cell(43, 34), cell(44, 35)]
        for cell in cells { try plant(cell) { row, column in row == last || column == last ? 0 : 5 } }
        let locked = folder.appendingPathComponent(here.tileName).path
        try FileManager.default.setAttributes([.immutable: true], ofItemAtPath: locked)
        defer { try? FileManager.default.setAttributes([.immutable: false], ofItemAtPath: locked) }
        var tiles = 0
        let (changed, failed) = try seams.settle(cells, of: cells) { tiles += 1 }
        XCTAssertEqual(changed, [cell(43, 34), cell(44, 35)])
        XCTAssertEqual(failed, [here])
        XCTAssertEqual(tiles, 4, "3, and 1 beside a tile that changed")
    }
    #endif

    /// At 55 deg the samples end 2 lines before the edge.
    func testAGapPastTheLastSamplesIsFilled() throws {
        let west = cell(55, 34), east = cell(55, 35)
        try plant(west) { _, column in [10, 20, 30, 40, 0, 60][column] }
        try plant(east) { _, _ in 60 }
        XCTAssertTrue(seams.isUnsettled(west))
        XCTAssertEqual(try settle([west, east]).changed, [west])
        XCTAssertEqual((0...last).map { try? height(west, 2, $0) }, [10, 20, 30, 40, 50, 60])
        XCTAssertFalse(seams.isUnsettled(west))
    }

    /// Of a source with a sample at every node, as FABDEM.
    func testASampleBeforeTheEdgeIsNotPutInLine() throws {
        let west = cell(55, 34), east = cell(55, 35)
        try plant(west) { _, column in column == last ? 100 : column == last - 1 ? 300 : 100 }
        try plant(east) { _, _ in 200 }
        XCTAssertEqual(try seams(.even).settle([west, east], of: [west, east]).changed, [west])
        XCTAssertEqual((0...last).map { try? height(west, 2, $0) }, [100, 100, 100, 100, 300, 200])
    }

    /// An older version repeated the row before the south edge with its gap.
    func testTheEndOfTheSouthEdgeIsFilledWithTheColumns() throws {
        let west = cell(55, 34)
        try plant(west) { _, column in column > 3 ? 0 : 160 }
        XCTAssertEqual(try settle([west]).changed, [west])
        for row in [2, last] {
            XCTAssertEqual((0...last).map { try? height(west, row, $0) }, [160, 160, 160, 160, 160, 160], "\(row)")
        }
        XCTAssertFalse(seams.isUnsettled(west))
    }

    /// The tile that has it may be to the east or to the south-east.
    func testASouthEdgeWithAKnownCornerIsFilled() throws {
        for (lat, owner) in [(44, cell(44, 35)), (55, cell(55, 35)), (55, cell(54, 35))] {
            for file in FileTools.contents(of: folder) { FileTools.removeIfPresent(file) }
            let west = cell(lat, 34), samples = lat == 44 ? last : last - 1
            try plant(west) { row, column in row == last || column >= samples ? 0 : 160 }
            try plant(owner) { _, _ in 160 }
            _ = try settle([west])
            XCTAssertEqual(
                (0...last).map { try? height(west, last, $0) },
                [160, 160, 160, 160, 160, 160],
                "\(lat) \(owner.name)"
            )
        }
    }

    /// The last row is of the tile to the south, and is no evidence of the columns.
    func testTheColumnsAreFilledBesideATileToTheSouth() throws {
        let west = cell(55, 34)
        try plant(west) { _, column in column > 3 ? 0 : 160 }
        try plant(cell(54, 34)) { _, _ in 40 }
        XCTAssertEqual(try settle([west]).changed, [west])
        XCTAssertEqual((0...last).map { try? height(west, 2, $0) }, [160, 160, 160, 160, 160, 160])
        XCTAssertEqual((0..<last).map { try? height(west, last, $0) }, [40, 40, 40, 40, 40])
        XCTAssertFalse(seams.isUnsettled(west))
    }

    /// 0 on the slope between 2 heights, or beside the sea, is a height.
    func testAZeroThatMayBeAHeightIsKept() throws {
        let west = cell(55, 34), east = cell(55, 35)
        for (near, far) in [(-5, 5), (0, 60), (40, 0)] {
            try plant(west) { _, column in Int16([1, 1, 1, near, 0, far][column]) }
            try plant(east) { _, _ in Int16(far) }
            XCTAssertEqual(try settle([west]).changed, [], "\(near) \(far)")
        }
    }

    /// Low ground beside the sea: a height of 0.4 m is 0.
    func testAZeroAmongHeightsIsAHeight() throws {
        let west = cell(55, 34), east = cell(55, 35)
        try plant(west) { row, column in Int16([-4, 3, -2, 3, row == 2 ? 0 : 1, 2][column]) }
        try plant(east) { _, _ in 2 }
        XCTAssertFalse(seams.isUnsettled(west))
        XCTAssertEqual(try settle([west, east]).changed, [])
    }

    /// From a raster that is not a tile here.
    func testAnEdgeWithHeightsAndNoNeighbourIsKept() throws {
        try plant(here) { row, column in column == last ? Int16(40 + row) : 5 }
        XCTAssertFalse(seams.isUnsettled(here))
        XCTAssertEqual(try settle([here]).changed, [])
    }

    /// With no tile to the south its edge is the row before it again.
    func testTheSouthEdgeFollowsTheRowBeforeIt() throws {
        let west = cell(55, 34)
        try plant(west) { _, _ in 100 }
        try plant(cell(55, 35)) { _, _ in 200 }
        XCTAssertEqual(try settle([west]).changed, [west])
        XCTAssertEqual((0...last).map { try? height(west, last - 1, $0) }, [100, 100, 100, 100, 150, 200])
        XCTAssertEqual((0...last).map { try? height(west, last, $0) }, [100, 100, 100, 100, 150, 200])
    }

    /// Those that take from a tile that changed are looked at again, and only on the map.
    func testAChangeReachesTheTilesAround() throws {
        let west = cell(44, 33), east = cell(44, 35)
        for (cell, height) in [(west, 1), (here, 2), (east, 3)] { try plant(cell) { _, _ in Int16(height) } }
        XCTAssertEqual(try seams.settle([here], of: [here, east]).changed, [here])
        XCTAssertEqual(try height(west, 1, last), 1)
        XCTAssertEqual(try seams.settle([here], of: [west, here]).changed, [])
        try plant(here) { _, _ in 2 }
        XCTAssertEqual(try seams.settle([here], of: [west, here]).changed, [west, here])
        XCTAssertEqual(try height(west, 1, last), 2)
    }

    func testAStopEndsTheSettling() throws {
        let cells = [here, cell(45, 34)]
        for cell in cells { try plant(cell) { row, column in row == last || column == last ? 0 : 10 } }
        var asked = 0
        XCTAssertThrowsError(
            try seams.settle(cells, of: cells) {
                asked += 1
                if asked == 2 { throw CancellationError() }
            }
        )
        XCTAssertFalse(seams.isUnsettled(here))
        XCTAssertTrue(seams.isUnsettled(cell(45, 34)))
    }
}
