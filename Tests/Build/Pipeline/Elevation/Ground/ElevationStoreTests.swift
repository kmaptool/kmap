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
        try plant("COP1", ["N44E034", "N44E035"])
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
        XCTAssertEqual(store.folder(of: (44, 34))?.lastPathComponent, "COP1")
        XCTAssertEqual(store.folder(of: (45, 35))?.lastPathComponent, "COP3")
        XCTAssertNil(store.folder(of: (45, 34)))
    }

    func testABurnedCopyGoesAheadOfItsOwnSourceAlone() throws {
        let store = relief("copernicus1,copernicus3").store
        try plant("COP1", ["N44E034"])
        try plant("COP3", ["N44E035"])
        let copy = try scratchFolder().appendingPathComponent("COP3", isDirectory: true)
        store.burned([copy])
        XCTAssertEqual(store.searchPaths().map(\.lastPathComponent), ["COP1", "COP3", "COP3"])
        XCTAssertEqual(store.searchPaths()[1], copy)
    }

    /// Their licences ask for it.
    func testTheMapCreditsTheSourcesItWasMadeFrom() throws {
        try plant("COP3", ["N44E034"])
        var recipe = context("copernicus1,copernicus3", workRoot: try scratchFolder()).recipe
        recipe.demLayer = true
        Paths.ensure(recipe.workDirectory)
        let build = PipelineFixture.context(recipe)
        let file = try XCTUnwrap(CopyrightFile(context: build, relief: Relief(recipe)).write())
        let text = try String(contentsOf: file, encoding: .utf8)
        XCTAssertTrue(text.contains("Elevation: copernicus3"), text)
    }
}
