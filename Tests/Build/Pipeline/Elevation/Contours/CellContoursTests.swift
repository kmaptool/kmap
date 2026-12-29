import XCTest

@testable import kmap

final class CellContoursTests: ReliefTestCase {
    private let cell = BBox(minLon: 34.2, minLat: 44.2, maxLon: 35, maxLat: 45)

    func testACellIsTracedIntoAFileNamedByItsNumber() async throws {
        try slope()
        let build = context(), folder = try scratchFolder()
        let file = try await tracer(build, into: folder).trace(cell, index: 7)
        XCTAssertEqual(file?.lastPathComponent, "contour0007.osm.pbf")
        XCTAssertEqual(FolderListing.contents(of: folder).map(\.lastPathComponent), ["contour0007.osm.pbf"])
        var tile = TileContentsReader()
        try PBFReader(url: folder.appendingPathComponent("contour0007.osm.pbf")).read(into: &tile)
        let first = ContourOutput.wayIDBase + 7 * ContourOutput.wayIDSlice
        XCTAssertEqual(tile.tile.ways.keys.min(), first)
        XCTAssertTrue(tile.tile.lons.values.allSatisfy { $0 >= cell.minLon - 1e-6 }, "past the cell")
    }

    func testContoursStopAtTheOutline() async throws {
        try slope()
        let build = context(), folder = try scratchFolder()
        let ring = OutlineRing(points: [(34.5, 44), (35, 44), (35, 45), (34.5, 45), (34.5, 44)])
        let mask = try XCTUnwrap(GroundMask(of: [RegionOutline(rings: [ring])]))
        _ = try await tracer(build, mask: mask, into: folder).trace(cell, index: 0)
        var tile = TileContentsReader()
        try PBFReader(url: folder.appendingPathComponent("contour0000.osm.pbf")).read(into: &tile)
        XCTAssertGreaterThan(tile.tile.lons.values.min() ?? 0, 34.4)
    }

    func testContoursStopAtTheWater() async throws {
        try slope()
        let folder = try scratchFolder(), shore = [(44.0, 34.0), (44, 34.6), (45, 34.6), (45, 34), (44, 34)]
        var water = WaterBodies()
        water.add(WaterRing(points: shore.flatMap { [Float($0.0), Float($0.1)] }, part: .pond))
        _ = try await tracer(context(), water: water, into: folder).trace(cell, index: 0)
        var tile = TileContentsReader()
        try PBFReader(url: folder.appendingPathComponent("contour0000.osm.pbf")).read(into: &tile)
        XCTAssertEqual(tile.tile.lons.values.min() ?? 0, 34.6, accuracy: 1e-3)
    }

    /// A ring of more points than a way may have, over water in 1 place. The pieces at its
    /// beginning are 1 line.
    func testALongRingCutOnceIs1LineInWays() async throws {
        try plant("COP3", "N44E034", side: 1201) { row, column in
            let isTop = (row - 600) * (row - 600) + (column - 600) * (column - 600) < 160_000
            return Int16((isTop ? 110 : 80) + (row * 7 + column * 13) % 9)
        }
        var recipe = context("copernicus3").recipe
        recipe.contourInterval = 100
        let shore = [(44.45, 34.6), (44.45, 34.95), (44.55, 34.95), (44.55, 34.6), (44.45, 34.6)]
        var water = WaterBodies()
        water.add(WaterRing(points: shore.flatMap { [Float($0.0), Float($0.1)] }, part: .pond))
        let folder = try scratchFolder(), whole = BBox(minLon: 34, minLat: 44, maxLon: 35, maxLat: 45)
        _ = try await tracer(PipelineFixture.context(recipe), water: water, into: folder).trace(whole, index: 0)
        var tile = TileContentsReader()
        try PBFReader(url: folder.appendingPathComponent("contour0000.osm.pbf")).read(into: &tile)
        let sizes = tile.tile.ways.values.map(\.count)
        XCTAssertGreaterThan(sizes.count, 1)
        XCTAssertEqual(sizes.filter { $0 < ContourLine.mostPoints }.count, 1, "\(sizes)")
    }

    /// The lines are held only while there is memory for them.
    func testACellWaitsForItsMemory() async throws {
        try plant("COP3", "N44E034", side: 21) { row, column in Int16(100 - row * 5 + column % 3) }
        let folder = try scratchFolder(), memory = MemoryBudget(bytes: 1), build = context("copernicus3")
        let started = Date()
        _ = try await tracer(build, into: folder).trace(cell, index: 1)
        let enough = 2 * Date().timeIntervalSince(started)
        FolderListing.contents(of: folder).forEach(FileTools.removeIfPresent)
        let tracer = tracer(build, into: folder, memory: memory), cell = cell
        let tracing = await memory.holding(1) {
            let tracing = Task { try await tracer.trace(cell, index: 0) }
            Thread.sleep(forTimeInterval: enough)
            XCTAssertEqual(FolderListing.contents(of: folder), [])
            return tracing
        }
        _ = try await tracing.value
        XCTAssertEqual(FolderListing.contents(of: folder).count, 1)
    }

    func testATileThatDoesNotReadCostsOnlyItsCell() async throws {
        // A source unknown to kmap, so its size is unknown too.
        try plant("OWN1", ["N44E034"])
        let build = context(), folder = try scratchFolder()
        _ = try await tracer(build, into: folder).trace(cell, index: 0)
        XCTAssertTrue(build.log.snapshot().contains { $0.severity == .warn && $0.text.hasPrefix("contour0000: ") })
        XCTAssertEqual(FolderListing.contents(of: folder), [])
    }

    func testACellWithNoElevationIsPassedOver() async throws {
        let build = context(), folder = try scratchFolder()
        let file = try await tracer(build, into: folder).trace(cell, index: 0)
        XCTAssertNil(file)
        XCTAssertEqual(build.log.snapshot().map(\.text), [])
    }

    func testEvery5thAnd10thContourIsHeavier() async throws {
        try plant("COP1", "N44E034", side: 21) { row, column in Int16(225 - row * 10 + column % 3) }
        var recipe = context().recipe
        recipe.contourInterval = 20
        let folder = try scratchFolder()
        _ = try await tracer(PipelineFixture.context(recipe), into: folder).trace(cell, index: 0)
        let ways = try TagReader.read(folder.appendingPathComponent("contour0000.osm.pbf")).ways.values
        let marks = Dictionary(ways.map { ($0["ele"], $0["contour_ext"]) }, uniquingKeysWith: { $1 })
        XCTAssertEqual(marks["80"], "elevation_minor")
        XCTAssertEqual(marks["100"], "elevation_medium")
        XCTAssertEqual(marks["200"], "elevation_major")
    }

    func testTheNodesOfEachCellHaveIDsOfTheirOwn() async throws {
        try slope()
        let build = context(), folder = try scratchFolder()
        var ids: [Set<Int64>] = []
        for index in 0..<2 {
            _ = try await tracer(build, into: folder).trace(cell, index: index)
            ids.append(Set(try TagReader.read(folder.appendingPathComponent("contour000\(index).osm.pbf")).nodes.keys))
        }
        XCTAssertFalse(ids[0].isEmpty)
        XCTAssertTrue(ids[0].isDisjoint(with: ids[1]))
    }

    private func tracer(
        _ build: BuildContext,
        mask: GroundMask? = nil,
        water: WaterBodies = WaterBodies(),
        into folder: URL,
        memory: MemoryBudget = MemoryBudget(bytes: 1 << 30)
    ) -> CellContours {
        CellContours(
            context: build,
            store: Relief(build).store,
            mask: mask,
            water: water,
            folder: folder,
            memory: memory
        )
    }

    /// Rises 100 m to the north, unevenly, so that no contour is a straight line.
    private func slope() throws {
        try plant("COP1", "N44E034", side: 21) { row, column in Int16(100 - row * 5 + column % 3) }
    }

    func testAStopIsHeardBeforeTheFileIsDone() async throws {
        try slope()
        let build = context(), folder = try scratchFolder()
        build.control.cancel()
        do {
            _ = try await tracer(build, into: folder).trace(cell, index: 0)
            XCTFail("traced after a stop")
        } catch {
            XCTAssertTrue(error is CancellationError, "\(error)")
        }
        XCTAssertEqual(FolderListing.contents(of: folder, extension: "pbf"), [])
    }
}
