import XCTest

@testable import kmap

final class ViewfinderDEMTests: XCTestCase {
    /// A .hgt has no header.
    func testATileIsCompleteByItsSize() throws {
        let tile = try scratchFolder().appendingPathComponent("N44E033.hgt")
        XCTAssertFalse(ViewfinderDEM.threeArcSeconds.grid.isWhole(tile))
        try FileTools.write(Data(count: 2 * 1201 * 1201 - 1), to: tile)
        XCTAssertFalse(ViewfinderDEM.threeArcSeconds.grid.isWhole(tile))
        try FileTools.write(Data(count: 2 * 1201 * 1201), to: tile)
        XCTAssertTrue(ViewfinderDEM.threeArcSeconds.grid.isWhole(tile))
        XCTAssertFalse(ViewfinderDEM.oneArcSecond.grid.isWhole(tile))
    }

    func testTheNamesAreThoseOfTheCache() {
        XCTAssertEqual(ViewfinderDEM.allCases.map(\.sourceID), ["view1", "view3"])
        XCTAssertEqual(ViewfinderDEM.allCases.map(\.directoryName), ["VIEW1", "VIEW3"])
        XCTAssertEqual(ViewfinderDEM.threeArcSeconds.indexFile.lastPathComponent, "viewfinderHgtIndex_3.txt")
    }
}
