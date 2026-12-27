import XCTest

@testable import kmap

final class RingSideTests: MatchTestCase {
    private let glade: [Int64] = [505, 506, 507, 508, 608, 708, 707, 706, 705, 605, 505]

    func testTheTurnIsReadThroughMissingCorners() {
        let way = glade.map(cell)
        XCTAssertEqual(RingSide.turn(of: [505, 507, 608, 707, 605].map(cell), along: way), .same)
        XCTAssertEqual(RingSide.turn(of: [605, 707, 608, 507, 505].map(cell), along: way), .opposite)
        XCTAssertEqual(RingSide.turn(of: [605, 505, 507].map(cell), along: way), .same, "over the start")
        XCTAssertEqual(RingSide.turn(of: [1, 2, 505].map(cell), along: way), .either)
    }

    func testARingIsInsideOrOutside() {
        let way = glade.map(cell)
        let within = [505, 508, 708, 705].map(cell), around = [505, 508, 708, 709, 409, 404].map(cell)
        XCTAssertTrue(RingSide.isInner(within, of: way, .same))
        XCTAssertFalse(RingSide.isInner(around, of: way, .same))
        XCTAssertTrue(RingSide.isInner(Array(within.reversed()), of: way, .opposite))
        XCTAssertFalse(RingSide.isInner(Array(around.reversed()), of: way, .opposite))
        XCTAssertTrue(RingSide.isInner(around, of: way, .either))
    }
}
