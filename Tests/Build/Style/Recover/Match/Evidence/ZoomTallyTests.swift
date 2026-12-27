import XCTest

@testable import kmap

final class ZoomTallyTests: XCTestCase {
    func testTalliesAreAddedZoomByZoom() {
        var one = ZoomTally(), other = ZoomTally()
        one.see(at: ZoomSet([22, 24]), extent: 5)
        other.see(at: ZoomSet([24]), extent: 7)
        other.see(at: ZoomSet([20]), extent: 1)
        let sum = one + other
        XCTAssertEqual(sum.count, 3)
        XCTAssertEqual([20, 22, 23, 24].map { sum.sighting(at: $0).count }, [1, 1, 0, 2])
        XCTAssertEqual([20, 22, 23, 24].map { sum.sighting(at: $0).extent }, [1, 5, 0, 12])
    }
}
