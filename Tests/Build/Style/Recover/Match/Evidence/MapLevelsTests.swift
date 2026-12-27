import XCTest

@testable import kmap

final class MapLevelsTests: XCTestCase {
    func testALevelIsShownUntilTheNextOne() {
        let levels = MapLevels(closest: ZoomSet([24]), others: ZoomSet([22, 20, 18]))
        XCTAssertEqual(Array(levels.all), [18, 20, 22, 24])
        for (seen, zooms) in [([22], [22, 23]), ([18, 22], [18, 19, 22, 23]), ([24], [24]), ([], [])] {
            XCTAssertEqual(Array(levels.zooms(of: ZoomSet(seen))), zooms)
        }
        XCTAssertEqual(levels.closeUp, [24])
    }

    /// Nothing is closer than the detail level.
    func testTheClosestLevelIsShownToTheEnd() {
        XCTAssertEqual(MapLevels(closest: ZoomSet([22]), others: ZoomSet([20])).closeUp, [22, 23, 24])
        XCTAssertEqual(Array(MapLevels().zooms(of: ZoomSet([23]))), [23, 24])
    }
}
