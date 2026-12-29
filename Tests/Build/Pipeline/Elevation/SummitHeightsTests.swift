import XCTest

@testable import kmap

final class SummitHeightsTests: ReliefTestCase {
    private let side = 1201

    func testTheHeightGoesIntoACopyTheLayerReadsFirst() throws {
        try hill()
        let build = try build("copernicus3"), relief = Relief(build)
        let cached = Paths.hgtCache.appendingPathComponent("COP3/N44E034.hgt")
        let before = try Data(contentsOf: cached)
        SummitHeights(context: build, relief: relief).burn([try summit("1060")])
        XCTAssertEqual(try Data(contentsOf: cached), before, "the cache is shared")
        let first = try XCTUnwrap(relief.store.folder(of: cell(44, 34)))
        XCTAssertTrue(first.path.contains("hgt-peaks"), first.path)
        XCTAssertNotEqual(try Data(contentsOf: first.appendingPathComponent("N44E034.hgt")), before)
    }

    func testNothingIsCopiedWhereSummitsStayAsMeasured() throws {
        try hill()
        let build = try build("copernicus3", fixes: false), relief = Relief(build)
        SummitHeights(context: build, relief: relief).burn([try summit("1060")])
        XCTAssertEqual(relief.store.folder(of: cell(44, 34)), CopernicusDEM.glo90.cacheDirectory)
        XCTAssertFalse(FileTools.exists(build.recipe.workDirectory.appendingPathComponent("hgt-peaks")))
    }

    func testAnExtractThatDoesNotReadLeavesTheLayerAsMeasured() throws {
        try hill()
        let broken = try scratchFolder().appendingPathComponent("broken.osm.pbf")
        try FileTools.write(Data("not a pbf".utf8), to: broken)
        let build = try build("copernicus3"), relief = Relief(build)
        SummitHeights(context: build, relief: relief).burn([broken])
        XCTAssertTrue(build.log.snapshot().contains { $0.text.hasPrefix("summit heights left out: ") })
        XCTAssertEqual(relief.store.folder(of: cell(44, 34)), CopernicusDEM.glo90.cacheDirectory)
    }

    func testTheCopiesOfAnEarlierRoundGo() throws {
        try hill()
        let build = try build("copernicus3"), relief = Relief(build)
        let stale = build.recipe.workDirectory.appendingPathComponent("hgt-peaks/COP1", isDirectory: true)
        Folders.ensure(stale)
        SummitHeights(context: build, relief: relief).burn([try summit("1060")])
        XCTAssertFalse(FileTools.exists(stale))
    }

    /// The layer would look for the copies that are gone.
    func testClearedCopiesAreNotOfTheLayer() throws {
        try hill()
        let build = try build("copernicus3"), relief = Relief(build)
        let heights = SummitHeights(context: build, relief: relief)
        heights.burn([try summit("1060")])
        heights.clear()
        XCTAssertEqual(relief.store.folder(of: cell(44, 34)), CopernicusDEM.glo90.cacheDirectory)
    }

    private func summit(_ height: String) throws -> URL {
        let url = try scratchFolder().appendingPathComponent("in.osm.pbf"), writer = try PBFWriter(to: url)
        writer.header()
        writer.nodes([
            PBFNode(id: 1, lat: 44.5, lon: 34.5, tags: [("natural", "peak"), ("ele", height)])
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

    func testAStopLeavesTheLayerAsMeasured() throws {
        try hill()
        let build = try build("copernicus3"), relief = Relief(build), extract = try summit("1060")
        build.control.cancel()
        SummitHeights(context: build, relief: relief).burn([extract])
        XCTAssertEqual(relief.store.folder(of: cell(44, 34)), CopernicusDEM.glo90.cacheDirectory)
        XCTAssertEqual(build.log.snapshot().map(\.text), [])
    }

    /// A file is in the place of the folder of its copies.
    func testASourceWhoseCopiesFailLeavesTheOthers() throws {
        try plant("COP3", "N44E034", side: side) { _, _ in 1000 }
        try plant("VIEW3", "N45E034", side: side) { _, _ in 1000 }
        let url = try scratchFolder().appendingPathComponent("in.osm.pbf"), writer = try PBFWriter(to: url)
        writer.header()
        writer.nodes(
            [44.5, 45.5].enumerated().map {
                PBFNode(id: Int64($0), lat: $1, lon: 34.5, tags: [("natural", "peak"), ("ele", "1050")])
            }
        )
        try writer.finish()
        for (failing, left) in [("COP3", "VIEW3"), ("VIEW3", "COP3")] {
            var recipe = context("copernicus3,view3", workRoot: try scratchFolder()).recipe
            recipe.demLayer = true
            recipe.fixSummits = true
            let build = PipelineFixture.context(recipe), relief = Relief(build)
            let heights = SummitHeights(context: build, relief: relief)
            let tiles = heights.tiles()
            XCTAssertEqual(tiles.count, 2)
            let root = recipe.workDirectory.appendingPathComponent("hgt-peaks", isDirectory: true)
            let summits = try SummitScan.summits(in: [url])
            // Longer than any file system allows.
            let long = String(repeating: "x", count: 300)
            let burned = heights.burn(
                summits,
                into: tiles.mapValues { files in
                    let folder = files.copy.deletingLastPathComponent().lastPathComponent
                    return folder == failing ? (files.source, files.copy.appendingPathExtension(long)) : files
                }
            )
            XCTAssertEqual(burned.values.map(\.lastPathComponent), [left])
            XCTAssertEqual(FolderListing.contents(of: root).map(\.lastPathComponent), [left])
            let texts = build.log.snapshot().map(\.text)
            XCTAssertEqual(texts.filter { $0.hasPrefix("summit heights left out: ") }.count, 1)
            XCTAssertTrue(texts.contains { $0.hasPrefix("1 summit height(s) written into 1 tile(s)") }, "\(texts)")
        }
    }

    #if !os(Windows)
    /// As a folder of another user. As root every file can be removed.
    func testCopiesThatStayAreNotOfThisBuild() throws {
        try XCTSkipIf(getuid() == 0)
        try hill()
        let build = try build("copernicus3"), relief = Relief(build)
        let old = build.recipe.workDirectory.appendingPathComponent("hgt-peaks/COP3", isDirectory: true)
        Folders.ensure(old)
        try FileTools.write(Data(count: side * side * 2), to: old.appendingPathComponent("N44E034.hgt"))
        try FileManager.default.setAttributes([.posixPermissions: 0o555], ofItemAtPath: old.path)
        defer { try? FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: old.path) }
        SummitHeights(context: build, relief: relief).burn([try summit("1060")])
        XCTAssertTrue(build.log.snapshot().contains { $0.text.hasPrefix("summit heights left out: ") })
        XCTAssertEqual(relief.store.folder(of: cell(44, 34)), Paths.hgtCache.appendingPathComponent("COP3"))
    }
    #endif

    /// The seam of a tile and the next one, of another source, is the same in both.
    func testASummitByTheSeamOf2SourcesRaisesBoth() throws {
        try plant("COP3", "N44E034", side: side) { _, _ in 1000 }
        try plant("VIEW3", "N45E034", side: side) { _, _ in 1000 }
        let url = try scratchFolder().appendingPathComponent("in.osm.pbf"), writer = try PBFWriter(to: url)
        writer.header()
        writer.nodes([
            PBFNode(id: 1, lat: 45 - 0.2 / 1200, lon: 34.5, tags: [("natural", "peak"), ("ele", "1050")])
        ])
        try writer.finish()
        var recipe = context("copernicus3,view3", workRoot: try scratchFolder()).recipe
        recipe.demLayer = true
        recipe.fixSummits = true
        let build = PipelineFixture.context(recipe), relief = Relief(build)
        SummitHeights(context: build, relief: relief).burn([url])
        let rows = try [("N44E034", 0), ("N45E034", 1200)].map { name, row -> Int in
            let cell = try XCTUnwrap(DegreeCell(name: name)), folder = try XCTUnwrap(relief.store.folder(of: cell))
            return try SummitTile(folder.appendingPathComponent(cell.tileName), of: cell).height(row, 600)
        }
        XCTAssertEqual(rows, [1050, 1050])
    }
}
