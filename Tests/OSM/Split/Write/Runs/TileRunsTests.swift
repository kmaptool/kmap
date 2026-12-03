import XCTest

@testable import kmap

final class TileRunsTests: XCTestCase {
    func testATileKeepsItsRunUntilCleared() {
        var runs = TileRuns(tiles: 5)
        XCTAssertTrue(runs.run(for: 4) == (0, true))
        XCTAssertTrue(runs.run(for: 1) == (1, true))
        XCTAssertTrue(runs.run(for: 4) == (0, false))
        XCTAssertEqual(Array(runs.tiles.prefix(runs.count)), [4, 1])
        runs.clear()
        XCTAssertEqual(runs.count, 0)
        XCTAssertTrue(runs.run(for: 1) == (0, true))
    }
}
