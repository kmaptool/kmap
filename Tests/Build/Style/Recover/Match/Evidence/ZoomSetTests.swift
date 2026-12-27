import XCTest

@testable import kmap

final class ZoomSetTests: XCTestCase {
    func testZoomsComeFromTheFurthestIn() {
        var zooms = ZoomSet([24, 0, 19])
        zooms.insert(19)
        zooms.formUnion(ZoomSet([21, 31]))
        XCTAssertEqual(Array(zooms), [0, 19, 21, 24, 31])
        XCTAssertEqual(zooms, ZoomSet([0, 19, 21, 24, 31]))
        XCTAssertEqual([zooms.coarsest, zooms.finest], [0, 31])
        XCTAssertEqual([0, 20, 21, 24, 31].map(zooms.next(after:)), [19, 21, 24, 31, nil])
        XCTAssertEqual([18, 19, 21, 22].map(zooms.contains), [false, true, true, false])
        XCTAssertFalse(zooms.isEmpty)
    }

    func testNoZooms() {
        let none = ZoomSet()
        XCTAssertTrue(none.isEmpty)
        XCTAssertEqual(Array(none), [])
        XCTAssertNil(none.coarsest)
        XCTAssertNil(none.finest)
        XCTAssertNil(none.next(after: 0))
    }
}
