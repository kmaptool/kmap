import XCTest

@testable import kmap

final class SummitHeightsTests: ReliefTestCase {
    private let side = 1201

    func testTheHeightGoesIntoACopyTheLayerReadsFirst() throws {
        try hill()
        let build = try build("copernicus3"), relief = Relief(build.recipe)
        let cached = Paths.hgtCache.appendingPathComponent("COP3/N44E034.hgt")
        let before = try Data(contentsOf: cached)
        SummitHeights(context: build, relief: relief).burn([try summit("1060")])
        XCTAssertEqual(try Data(contentsOf: cached), before, "the cache is shared")
        let first = try XCTUnwrap(relief.store.searchPaths().first)
        XCTAssertTrue(first.path.contains("hgt-peaks"), first.path)
        XCTAssertNotEqual(try Data(contentsOf: first.appendingPathComponent("N44E034.hgt")), before)
    }

    func testNothingIsCopiedWhereSummitsStayAsMeasured() throws {
        try hill()
        let build = try build("copernicus3", fixes: false), relief = Relief(build.recipe)
        SummitHeights(context: build, relief: relief).burn([try summit("1060")])
        XCTAssertEqual(relief.store.searchPaths().map(\.lastPathComponent), ["COP3"])
        XCTAssertFalse(FileTools.exists(build.recipe.workDirectory.appendingPathComponent("hgt-peaks")))
    }

    func testAnExtractThatDoesNotReadLeavesTheLayerAsMeasured() throws {
        try hill()
        let broken = try scratchFolder().appendingPathComponent("broken.osm.pbf")
        try FileTools.write(Data("not a pbf".utf8), to: broken)
        let build = try build("copernicus3"), relief = Relief(build.recipe)
        SummitHeights(context: build, relief: relief).burn([broken])
        XCTAssertTrue(build.log.snapshot().contains { $0.text.hasPrefix("summit heights left out: ") })
        XCTAssertEqual(relief.store.searchPaths().map(\.lastPathComponent), ["COP3"])
    }

    func testTheCopiesOfAnEarlierRoundGo() throws {
        try hill()
        let build = try build("copernicus3"), relief = Relief(build.recipe)
        let stale = build.recipe.workDirectory.appendingPathComponent("hgt-peaks/COP1", isDirectory: true)
        Paths.ensure(stale)
        SummitHeights(context: build, relief: relief).burn([try summit("1060")])
        XCTAssertFalse(FileTools.exists(stale))
    }

    private func summit(_ height: String) throws -> URL {
        let url = try scratchFolder().appendingPathComponent("in.osm.pbf"), writer = try PBFWriter(to: url)
        writer.header()
        writer.nodes([
            PBFWriter.Node(id: 1, lat: 44.5, lon: 34.5, tags: [("natural", "peak"), ("ele", height)])
        ])
        try writer.finish()
        return url
    }

    private func build(_ sources: String, fixes: Bool = true) throws -> BuildContext {
        var recipe = context(sources, workRoot: try scratchFolder()).recipe
        recipe.demLayer = true
        recipe.fixSummits = fixes
        return PipelineFixture.context(recipe)
    }

    /// 1000 m, with 1040 at the summit.
    private func hill() throws {
        try plant("COP3", "N44E034", side: side) { row, column in
            abs(row - 600) + abs(column - 600) < 4 ? 1040 : 1000
        }
    }
}
