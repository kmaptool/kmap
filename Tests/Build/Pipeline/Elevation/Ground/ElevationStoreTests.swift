import XCTest

@testable import kmap

final class ElevationStoreTests: ReliefTestCase {
    func testTheSourcesUsedAreTheOnesTheCellsCameFrom() throws {
        try plant("COP1", ["N44E034", "N44E035", "N45E034"])
        try plant("VIEW3", ["N44E034", "N45E035", "N50E040"])
        try plant("GED1", ["N50E040"])
        XCTAssertEqual(relief().store.sourcesUsed(), ["copernicus1", "view3"])
    }

    func testNoCellsMeansNoSourcesUsed() {
        XCTAssertEqual(relief().store.sourcesUsed(), [])
    }

    /// Not the finest folder the shared cache holds.
    func testTheArcSecondsFollowTheMapsOwnCells() throws {
        let store = relief("copernicus1,copernicus3").store
        try plant("COP1", ["N10E010"])
        try plant("COP3", ["N44E034", "N44E035", "N45E034", "N45E035"])
        XCTAssertFalse(store.isOneArcSecond)
        try plant("COP1", ["N44E034"])
        XCTAssertFalse(store.isOneArcSecond, "1 of 4")
        try plant("COP1", ["N44E035"])
        XCTAssertTrue(store.isOneArcSecond, "half of the cells are enough")
    }

    func testTheFoldersAreWalkedOnceUntilTilesLand() throws {
        let store = relief("copernicus1,copernicus3").store
        try plant("COP3", ["N44E034"])
        XCTAssertEqual(store.searchPaths().map(\.lastPathComponent), ["COP3"])
        try plant("COP1", ["N44E034"])
        XCTAssertEqual(store.searchPaths().map(\.lastPathComponent), ["COP3"])
        store.forget()
        XCTAssertEqual(store.searchPaths().map(\.lastPathComponent), ["COP1", "COP3"])
    }

    func testACellIsCountedAndTakenWhereverItIsHeld() throws {
        let store = relief("copernicus1,copernicus3").store
        try plant("COP1", ["N44E034", "N10E010"])
        try plant("COP3", ["N44E034", "N45E035"])
        XCTAssertEqual(store.count(), 2)
        XCTAssertEqual(store.folder(of: cell(44, 34))?.lastPathComponent, "COP1")
        XCTAssertEqual(store.folder(of: cell(45, 35))?.lastPathComponent, "COP3")
        XCTAssertNil(store.folder(of: cell(45, 34)))
    }

    /// A file of another cell beside it is of an earlier build.
    func testABurnedCopyGoesAheadForItsOwnCellAlone() throws {
        let store = relief("copernicus1,copernicus3").store
        try plant("COP3", ["N44E034", "N44E035"])
        let copy = try scratchFolder().appendingPathComponent("COP3", isDirectory: true)
        store.burned([cell(44, 34): copy])
        XCTAssertEqual(store.folder(of: cell(44, 34)), copy)
        XCTAssertEqual(store.folder(of: cell(44, 35)), CopernicusDEM.glo90.cacheDirectory)
        XCTAssertEqual(store.sourcesUsed(), ["copernicus3"])
        store.burned([:])
        XCTAssertEqual(store.folder(of: cell(44, 34)), CopernicusDEM.glo90.cacheDirectory)
    }

    /// Their licences require it.
    func testTheMapCreditsTheSourcesItWasMadeFrom() throws {
        try plant("COP3", ["N44E034"])
        var recipe = context("copernicus1,copernicus3", workRoot: try scratchFolder()).recipe
        recipe.demLayer = true
        Paths.ensure(recipe.workDirectory)
        let build = PipelineFixture.context(recipe)
        let file = try XCTUnwrap(CopyrightFile(context: build, relief: Relief(build)).write())
        let text = try String(contentsOf: file, encoding: .utf8)
        XCTAssertTrue(text.contains("Elevation: copernicus3"), text)
    }

    /// It would be flat ground, though another source has the cell.
    func testATileCutShortIsNoTile() throws {
        let store = relief("copernicus1,copernicus3").store
        try plant("COP1", ["N44E034"])
        try plant("COP3", ["N44E034"])
        try FileTools.write(Data("cut".utf8), to: CopernicusDEM.glo30.cachedTile(cell(44, 34)))
        XCTAssertEqual(store.folder(of: cell(44, 34))?.lastPathComponent, "COP3")
        let sources = ElevationSources(DEMSourceList("copernicus1,copernicus3"))
        XCTAssertEqual(sources.left([cell(44, 34)], to: CopernicusDEM.glo90), [cell(44, 34)])
    }

    /// To a folder of tiles kept elsewhere.
    func testATileMayBeALink() throws {
        let store = relief().store, real = try scratchFolder().appendingPathComponent("N44E034.hgt")
        try plant("COP1", ["N44E034"])
        let tile = CopernicusDEM.glo30.cachedTile(cell(44, 34))
        try FileTools.move(tile, to: real)
        do { try FileManager.default.createSymbolicLink(at: tile, withDestinationURL: real) } catch {
            throw XCTSkip("no right to make a link")
        }
        XCTAssertTrue(CopernicusDEM.glo30.has(cell(44, 34)))
        XCTAssertNotNil(store.folder(of: cell(44, 34)))
    }
}
