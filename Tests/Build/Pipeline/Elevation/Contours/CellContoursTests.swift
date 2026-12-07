import XCTest

@testable import kmap

final class CellContoursTests: ReliefTestCase {
    private let cell = BBox(minLon: 34.2, minLat: 44.2, maxLon: 35, maxLat: 45)

    func testACellIsTracedIntoAFileNamedByItsNumber() throws {
        try slope()
        let build = context(), folder = try scratchFolder()
        try tracer(build, into: folder).trace(cell, index: 7)
        XCTAssertEqual(FileTools.contents(of: folder).map(\.lastPathComponent), ["contour0007.osm.pbf"])
        var tile = TileContentsReader()
        try PBFReader(url: folder.appendingPathComponent("contour0007.osm.pbf")).read(into: &tile)
        let first = ContourOutput.wayIDBase + 7 * ContourOutput.wayIDSlice
        XCTAssertEqual(tile.tile.ways.keys.min(), first)
        XCTAssertTrue(tile.tile.lons.values.allSatisfy { $0 >= cell.minLon - 1e-6 }, "past the cell")
    }

    func testContoursStopAtTheOutline() throws {
        try slope()
        let build = context(), folder = try scratchFolder()
        let ring = RegionOutline.Ring(
            subtract: false,
            points: [(34.5, 44), (35, 44), (35, 45), (34.5, 45), (34.5, 44)]
        )
        let mask = try XCTUnwrap(GroundMask(regions: [[ring]]))
        try tracer(build, mask: mask, into: folder).trace(cell, index: 0)
        var tile = TileContentsReader()
        try PBFReader(url: folder.appendingPathComponent("contour0000.osm.pbf")).read(into: &tile)
        XCTAssertGreaterThan(tile.tile.lons.values.min() ?? 0, 34.4)
    }

    func testATileThatDoesNotReadCostsOnlyItsCell() throws {
        try plant("COP1", ["N44E034"])
        let build = context(), folder = try scratchFolder()
        try FileTools.write(Data(count: 7), to: Paths.hgtCache.appendingPathComponent("COP1/N44E034.hgt"))
        XCTAssertNoThrow(try tracer(build, into: folder).trace(cell, index: 0))
        XCTAssertTrue(build.log.snapshot().contains { $0.severity == .warn && $0.text.hasPrefix("contour0000: ") })
        XCTAssertEqual(FileTools.contents(of: folder), [])
    }

    func testACellWithNoElevationIsPassedOver() throws {
        let build = context(), folder = try scratchFolder()
        try tracer(build, into: folder).trace(cell, index: 0)
        XCTAssertEqual(build.log.snapshot().map(\.text), [])
    }

    func testEvery5thAnd10thContourIsHeavier() throws {
        try plant("COP1", "N44E034", side: 21) { row, column in Int16(225 - row * 10 + column % 3) }
        var recipe = context().recipe
        recipe.contourInterval = 20
        let folder = try scratchFolder()
        try tracer(PipelineFixture.context(recipe), into: folder).trace(cell, index: 0)
        let ways = try TagReader.read(folder.appendingPathComponent("contour0000.osm.pbf")).ways.values
        let marks = Dictionary(ways.map { ($0["ele"], $0["contour_ext"]) }, uniquingKeysWith: { $1 })
        XCTAssertEqual(marks["80"], "elevation_minor")
        XCTAssertEqual(marks["100"], "elevation_medium")
        XCTAssertEqual(marks["200"], "elevation_major")
    }

    func testTheNodesOfEachCellHaveIDsOfTheirOwn() throws {
        try slope()
        let build = context(), folder = try scratchFolder()
        let ids = try (0..<2).map { index -> Set<Int64> in
            try tracer(build, into: folder).trace(cell, index: index)
            return Set(try TagReader.read(folder.appendingPathComponent("contour000\(index).osm.pbf")).nodes.keys)
        }
        XCTAssertFalse(ids[0].isEmpty)
        XCTAssertTrue(ids[0].isDisjoint(with: ids[1]))
    }

    private func tracer(_ build: BuildContext, mask: GroundMask? = nil, into folder: URL) -> CellContours {
        CellContours(
            context: build,
            store: Relief(build.recipe).store,
            mask: mask,
            water: WaterBodies(),
            folder: folder
        )
    }

    /// Rises 100 m to the north, uneven so no contour is a straight line.
    private func slope() throws {
        try plant("COP1", "N44E034", side: 21) { row, column in Int16(100 - row * 5 + column % 3) }
    }
}
