import XCTest

@testable import kmap

final class ZoomWindowTests: XCTestCase {
    private let window = ZoomWindow(finest: 18, coarsest: 22)

    func testARungOutsideFillsTheGap() {
        XCTAssertEqual(window.toggling(24), ZoomWindow(finest: 18, coarsest: 24))
        XCTAssertEqual(window.toggling(16), ZoomWindow(finest: 16, coarsest: 22))
    }

    func testARungAtAnEndGoesAlone() {
        XCTAssertEqual(window.toggling(18), ZoomWindow(finest: 19, coarsest: 22))
        XCTAssertEqual(window.toggling(22), ZoomWindow(finest: 18, coarsest: 21))
    }

    func testARungInTheMiddleTakesTheShorterSide() {
        XCTAssertEqual(window.toggling(19), ZoomWindow(finest: 20, coarsest: 22))
        XCTAssertEqual(window.toggling(21), ZoomWindow(finest: 18, coarsest: 20))
        XCTAssertEqual(window.toggling(20), ZoomWindow(finest: 21, coarsest: 22))
    }

    func testTheLastRungStays() {
        XCTAssertNil(ZoomWindow(finest: 20, coarsest: 20).toggling(20))
    }
}
