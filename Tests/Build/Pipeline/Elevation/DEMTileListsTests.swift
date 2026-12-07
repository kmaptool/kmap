import XCTest

@testable import kmap

final class DEMTileListsTests: XCTestCase {
    func testOnlyPublishedCellsAreAskedFor() {
        let cells: [(lat: Int, lon: Int)] = [(44, 33), (44, 34), (43, 33)]
        let some = DEMTileLists.published(cells, in: ["N44E033", "N43E033", "N50E050"])
        XCTAssertEqual(some.asked.map { HGTName.of(lat: $0.lat, lon: $0.lon) }, ["N44E033", "N43E033"])
        XCTAssertEqual(some.unpublished, 1)
        let blind = DEMTileLists.published(cells, in: nil)
        XCTAssertEqual(blind.asked.count, 3)
        XCTAssertEqual(blind.unpublished, 0)
        let none = DEMTileLists.published(cells, in: ["N50E050"])
        XCTAssertTrue(none.asked.isEmpty)
        XCTAssertEqual(none.unpublished, 3)
    }
}
