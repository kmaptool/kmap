import XCTest

@testable import kmap

/// The posts are 30 m apart. A missing tile and the void marker -32768 give nil.
final class TerrainTests: XCTestCase {
    private var directory = URL(fileURLWithPath: "/tmp")
    private let size = 3601

    override func setUpWithError() throws {
        directory = URL(fileURLWithPath: NSTemporaryDirectory())
            .appendingPathComponent("kmap-terrain-tests-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
    }

    override func tearDownWithError() throws {
        try? FileManager.default.removeItem(at: directory)
    }

    /// The height changes only from north to south. Row 0 is the north edge.
    private func writeRows(_ name: String, _ height: (Int) -> Int16) throws {
        try HGTFixture.rowConstant(at: directory.appendingPathComponent(name), height)
    }

    /// The height changes only from west to east.
    private func writeColumns(_ name: String, _ height: (Int) -> Int16) throws {
        let row = (0..<size).map(height)
        try HGTFixture.rows(at: directory.appendingPathComponent(name)) { _ in row }
    }

    private func writeFlat(_ name: String, _ height: Int16) throws {
        try HGTFixture.constant(height, at: directory.appendingPathComponent(name))
    }

    func testAHeightComesBackFromThePostNearestThePoint() throws {
        // The height is the number of the row.
        try writeRows("N44E033.hgt") { row in Int16(row % 30000) }
        let terrain = Terrain(directory: directory)
        // The top row is at 45 N.
        XCTAssertEqual(terrain.elevation(45.0, 33.5) ?? -1, 0, accuracy: 0.5)
        // The bottom row is 44 N.
        XCTAssertEqual(terrain.elevation(44.0, 33.5) ?? -1, Double(size - 1), accuracy: 0.5)
        // Halfway down.
        XCTAssertEqual(
            terrain.elevation(44.5, 33.5) ?? -1,
            Double(size - 1) / 2,
            accuracy: 1
        )
    }

    func testEachTileIsReadFromTheFirstDirectoryHoldingIt() throws {
        // The first folder is used, and the next one only for its gaps.
        let first = directory.appendingPathComponent("first")
        let second = directory.appendingPathComponent("second")
        for dir in [first, second] {
            try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        }
        try HGTFixture.constant(100, at: first.appendingPathComponent("N44E033.hgt"))
        try HGTFixture.constant(200, at: second.appendingPathComponent("N44E033.hgt"))
        try HGTFixture.constant(300, at: second.appendingPathComponent("N45E033.hgt"))
        let terrain = Terrain(directories: [first, second])
        XCTAssertEqual(terrain.elevation(44.5, 33.5), 100)
        XCTAssertEqual(terrain.elevation(45.5, 33.5), 300)
        XCTAssertNil(terrain.elevation(46.5, 33.5))
    }

    /// 3 arc-seconds, 1201 posts a side. The height is the number of the row.
    private func writeCoarse(_ url: URL) throws {
        let side = 1201
        var bytes = [UInt8](repeating: 0, count: side * side * 2)
        for row in 0..<side {
            for column in 0..<side {
                bytes[(row * side + column) * 2] = UInt8(row >> 8)
                bytes[(row * side + column) * 2 + 1] = UInt8(row & 0xFF)
            }
        }
        try FileTools.write(Data(bytes), to: url)
    }

    /// By its own grid, to its south edge.
    func testA3ArcSecondTileIsReadByItsOwnGrid() throws {
        try writeCoarse(directory.appendingPathComponent("N44E033.hgt"))
        let terrain = Terrain(directory: directory)
        XCTAssertEqual(terrain.elevation(45.0, 33.5), 0, "the northern edge is row 0")
        XCTAssertEqual(terrain.elevation(44.5, 33.5), 600, "halfway down is row 600 of 1200")
        XCTAssertEqual(terrain.elevation(44.0, 33.5), 1200, "the southern edge is the last row")
    }

    /// 1 m per row of 3 arc-seconds, 92.7 m, is 0.62 deg. By 1 arc-second it would be 1.85.
    func testTheSlopeOfACoarseTileStepsByItsOwnPosts() throws {
        try writeCoarse(directory.appendingPathComponent("N44E033.hgt"))
        let terrain = Terrain(directory: directory)
        let slope = try XCTUnwrap(terrain.slope(44.5, 33.5))
        XCTAssertEqual(slope, atan(1 / 92.7) * 180 / .pi, accuracy: 0.01)
    }

    /// A post is 30.9 m apart from north to south, and 10.8 m from west to east.
    func testTheSlopeEastwardGrowsTowardsThePole() throws {
        try writeColumns("N69E033.hgt") { column in Int16(column * 5) }
        let slope = try XCTUnwrap(Terrain(directory: directory).slope(69.5, 33.5))
        XCTAssertEqual(slope, atan(5 / (30.9 * cos(69.5 * .pi / 180))) * 180 / .pi, accuracy: 0.1)
    }

    func testColumnsRunEastFromTheTilesWesternEdge() throws {
        try writeColumns("N44E033.hgt") { column in Int16(column % 30000) }
        let terrain = Terrain(directory: directory)
        XCTAssertEqual(terrain.elevation(44.5, 33.0) ?? -1, 0, accuracy: 0.5)
        XCTAssertEqual(terrain.elevation(44.5, 34.0) ?? -1, Double(size - 1), accuracy: 0.5)
    }

    func testAVoidIsNoAnswerRatherThanSeaLevel() throws {
        // -32768 marks a hole in the survey.
        try writeFlat("N44E033.hgt", -32768)
        XCTAssertNil(Terrain(directory: directory).elevation(44.5, 33.5))
    }

    func testGroundThatIsSimplyMissingIsNoAnswerEither() {
        XCTAssertNil(Terrain(directory: directory).elevation(10.5, 20.5))
        XCTAssertNil(Terrain(directory: directory).slope(10.5, 20.5))
    }

    func testTilesSouthAndWestAreNamedAsSuch() throws {
        try writeFlat("S34W071.hgt", 500)
        let terrain = Terrain(directory: directory)
        XCTAssertEqual(terrain.elevation(-33.5, -70.5) ?? 0, 500, accuracy: 0.5)
    }

    func testFlatGroundHasNoSlope() throws {
        try writeFlat("N44E033.hgt", 100)
        XCTAssertEqual(
            Terrain(directory: directory).slope(44.5, 33.5) ?? -1,
            0,
            accuracy: 0.01
        )
    }

    func testAStepOfOnePostHeightIsAboutFortyFiveDegrees() throws {
        // A post is 30.9 m of latitude, so a rise of 30.9 m is 45 deg.
        try writeRows("N44E033.hgt") { row in
            Double(row) * 30.9 < 30000 ? Int16(Double(row) * 30.9) : 0
        }
        let slope = Terrain(directory: directory).slope(44.9, 33.5)
        XCTAssertNotNil(slope)
        XCTAssertEqual(slope ?? 0, 45, accuracy: 2)
    }

    func testAPointOnTheTileEdgeStaysInsideTheFile() throws {
        try writeFlat("N44E033.hgt", 42)
        let terrain = Terrain(directory: directory)
        for (lat, lon) in [(44.0, 33.0), (45.0, 34.0), (44.0, 34.0), (45.0, 33.0)] {
            XCTAssertEqual(
                terrain.elevation(lat, lon) ?? 0,
                42,
                accuracy: 0.5,
                "\(lat),\(lon)"
            )
        }
    }

    /// On the grid of another size its heights would be of other places.
    func testATileCutShortIsNoTile() throws {
        let tile = directory.appendingPathComponent("N44E033.hgt")
        try writeCoarse(tile)
        try FileTools.write(try Data(contentsOf: tile).dropLast(2000), to: tile)
        let terrain = Terrain(directory: directory)
        XCTAssertNil(terrain.elevation(44.5, 33.5))
    }

    func testTheSameTileIsOnlyReadOnce() throws {
        // Tiles are cached, so the file may be gone.
        try writeFlat("N44E033.hgt", 7)
        let terrain = Terrain(directory: directory)
        XCTAssertEqual(terrain.elevation(44.5, 33.5) ?? 0, 7, accuracy: 0.5)
        try FileManager.default.removeItem(at: directory.appendingPathComponent("N44E033.hgt"))
        XCTAssertEqual(terrain.elevation(44.6, 33.6) ?? 0, 7, accuracy: 0.5)
    }

    /// As the roads of an extract across it are.
    func testALongitudePast180IsOfTheCellThatIsThere() throws {
        try writeColumns("S17W180.hgt") { column in column == 3600 ? 1000 : 5 }
        let terrain = Terrain(directory: directory)
        for lon in [180.5, -179.5, 180, -180] { XCTAssertEqual(terrain.elevation(-16.6, lon), 5, "\(lon)") }
        XCTAssertEqual(terrain.slope(-16.6, 180.5), 0)
        try writeFlat("S18E179.hgt", 7)
        for lon in [180.0, -180] { XCTAssertEqual(terrain.elevation(-17.5, lon), 7, "\(lon), only to the west") }
    }

    /// A gap over the halfway line between 2 posts is not a step of 30 m.
    func testTheGroundBetweenPostsIsReadBetweenThem() throws {
        try writeRows("N44E033.hgt") { row in Int16(row % 30000) }
        let terrain = Terrain(directory: directory)
        let step = 1.0 / Double(size - 1)
        XCTAssertEqual(terrain.elevation(44.5 - step / 4, 33.5) ?? -1, Double(size - 1) / 2 + 0.25, accuracy: 0.01)
    }
}
