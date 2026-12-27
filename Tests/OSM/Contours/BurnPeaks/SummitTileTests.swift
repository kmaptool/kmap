import XCTest

@testable import kmap

final class SummitTileTests: XCTestCase {
    /// 5 samples a side, 100 m high, but for those given.
    private func tile(_ name: String, _ heights: [Int: Int16] = [:]) throws -> SummitTile {
        let bytes = (0..<25).flatMap { at in withUnsafeBytes(of: (heights[at] ?? 100).bigEndian) { Array($0) } }
        let path = try scratchFolder().appendingPathComponent(name)
        try Data(bytes).write(to: path)
        return try SummitTile(path, of: try XCTUnwrap(DegreeCell(file: name)))
    }

    func testAPlaceHasTheNearestCell() throws {
        let tile = try tile("N44E033.hgt")
        XCTAssertTrue(tile.cell(at: 45, 33) == (0, 0))
        XCTAssertTrue(tile.cell(at: 44.5, 33.5) == (2, 2))
        XCTAssertTrue(tile.cell(at: 44, 34) == (4, 4))
        XCTAssertTrue(try self.tile("N44W180.hgt").cell(at: 45, 179.75) == (0, -1), "across 180")
    }

    /// At a pole a degree of longitude has no length.
    func testTheReachIsATileAtMost() throws {
        let tile = try tile("S90E000.hgt")
        XCTAssertTrue(tile.reach(of: 100, at: -90) == (1, 5))
        XCTAssertTrue(tile.reach(of: 1e300, at: 0) == (5, 5))
        XCTAssertTrue(tile.reach(of: GroundMetres.perDegree / 2, at: 0) == (2, 2))
    }

    func testOnlyLowerGroundIsRaised() throws {
        var tile = try tile("N44E033.hgt", [6: 500, 7: 0, 8: -32768, 11: -20])
        XCTAssertEqual(tile.raise((1...3, 1...3), to: 300), 6)
        XCTAssertTrue(tile.isChanged)
        XCTAssertEqual(
            (0..<25).map { tile.height($0 / 5, $0 % 5) },
            [
                100, 100, 100, 100, 100,
                100, 500, 0, -32768, 100,
                100, 300, 300, 300, 100,
                100, 300, 300, 300, 100,
                100, 100, 100, 100, 100
            ]
        )
    }

    func testTheTilesBesideACorner() throws {
        XCTAssertEqual(
            try tile("N44E179.hgt").neighbours(of: (-1...1, 3...5)),
            cells("N45E179", "N45W180", "N44W180")
        )
        XCTAssertEqual(try tile("N44E033.hgt").neighbours(of: (1...3, 1...3)), [])
        XCTAssertEqual(try tile("N44E033.hgt").neighbours(of: (0...4, 1...3)), cells("N45E033", "N43E033"))
    }

    func testTheGroundOfAWindowIsTheSameOnTheNextTile() throws {
        let tile = try tile("N44E179.hgt"), beside = try self.tile("N44W180.hgt")
        let square = tile.square(of: (1...3, 3...5))
        XCTAssertEqual([square.south, square.west, square.north, square.east], [44.25, 179.75, 44.75, 180.25])
        XCTAssertTrue(tile.window(of: square) == (1...3, 3...5))
        XCTAssertTrue(beside.window(of: square) == (1...3, -1...1))
        // Past the tile there is nothing to raise.
        var far = tile
        XCTAssertEqual(far.raise((-3 ... -1, 0...2), to: 900), 0)
        XCTAssertNil(far.ground(in: (5...7, 0...2)))
    }

    func testAFileThatIsNoSquareIsRefused() throws {
        let path = try scratchFolder().appendingPathComponent("N44E033.hgt")
        try Data(count: 14).write(to: path)
        XCTAssertThrowsError(try SummitTile(path, of: cell(44, 33)))
    }
}
