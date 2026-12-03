import XCTest

@testable import kmap

final class GridRectTests: XCTestCase {
    private let rect = GridRect(minLat: -1, minLon: 2, maxLat: 3, maxLon: 4)

    func testCellsBecomeAnAreaAndBack() {
        XCTAssertEqual(rect.area, TileArea(minLat: -2048, minLon: 4096, maxLat: 6144, maxLon: 8192))
        XCTAssertEqual(GridRect(covering: rect.area), rect)
        let off = TileArea(minLat: 1, minLon: -1, maxLat: 2049, maxLon: 1)
        XCTAssertEqual(GridRect(covering: off), GridRect(minLat: 0, minLon: -1, maxLat: 2, maxLon: 1), "rounded out")
    }

    func testACutPartsTheRectangleOnEitherAxis() {
        let lats = rect.cut(at: 1, along: .lat), lons = rect.cut(at: 3, along: .lon)
        XCTAssertEqual(lats.lower, GridRect(minLat: -1, minLon: 2, maxLat: 1, maxLon: 4))
        XCTAssertEqual(lats.upper, GridRect(minLat: 1, minLon: 2, maxLat: 3, maxLon: 4))
        XCTAssertEqual(lons.lower.span(along: .lon), 2..<3)
        XCTAssertEqual(lons.upper.span(along: .lon), 3..<4)
        XCTAssertEqual(rect.longerAxis, .lat)
    }

    func testNothingGrowsToWhatItIsExtendedBy() {
        var box = GridRect.nothing
        XCTAssertEqual(box.rows * box.columns, 0)
        box.extend(by: rect)
        XCTAssertEqual(box, rect)
        XCTAssertTrue(box.contains(lat: -1, lon: 2))
        XCTAssertFalse(box.contains(lat: 3, lon: 2), "half-open")
    }
}
