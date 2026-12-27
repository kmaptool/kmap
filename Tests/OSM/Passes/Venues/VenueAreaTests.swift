import XCTest

@testable import kmap

final class VenueAreaTests: XCTestCase {
    private func area(_ ring: [(x: Double, y: Double)]) throws -> VenueArea {
        try XCTUnwrap(VenueArea(id: .way(1), seen: 0, venue: Venue(tag: "amenity=cafe", name: ""), rings: [ring]))
    }

    func testAPointInsideAndOutsideARing() throws {
        let square = try area([(0, 0), (10, 0), (10, 10), (0, 10), (0, 0)])
        XCTAssertTrue(square.contains((5, 5)))
        for point in [(15, 5), (-1, 5), (5, 15)] as [(Double, Double)] { XCTAssertFalse(square.contains(point)) }
    }

    func testAConcaveRingIsNotFooledByItsBoundingBox() throws {
        // An L, with a corner of its box outside the ring.
        let ell = try area([(0, 0), (10, 0), (10, 4), (4, 4), (4, 10), (0, 10), (0, 0)])
        XCTAssertTrue(ell.contains((2, 2)))
        XCTAssertTrue(ell.contains((8, 2)))
        XCTAssertFalse(ell.contains((8, 8)))
    }

    func testALineIsNoArea() {
        XCTAssertNil(
            VenueArea(
                id: .way(1),
                seen: 0,
                venue: Venue(tag: "amenity=cafe", name: ""),
                rings: [[(0, 0), (1, 1), (0, 0)]]
            )
        )
    }

    func testTheCentreOfAnInnerAreaIsInTheRing() throws {
        let ell = try area([(0, 0), (10, 0), (10, 4), (4, 4), (4, 10), (0, 10), (0, 0)])
        XCTAssertTrue(ell.encloses(try area([(1, 1), (3, 1), (3, 3), (1, 3), (1, 1)])))
        XCTAssertFalse(ell.encloses(try area([(6, 6), (8, 6), (8, 8), (6, 8), (6, 6)])), "in its box only")
        XCTAssertFalse(ell.encloses(try area([(1, 1), (12, 1), (12, 3), (1, 3), (1, 1)])), "past its box")
    }

    func testAHoleIsNotInTheAreaAndASecondRingIs() throws {
        func square(_ x: Double, _ side: Double) -> VenueArea.Ring {
            [(x, x), (x + side, x), (x + side, x + side), (x, x + side), (x, x)]
        }
        let area = try XCTUnwrap(
            VenueArea(
                id: .relation(1),
                seen: 0,
                venue: Venue(tag: "a", name: ""),
                rings: [square(0, 10), square(3, 4), square(20, 2)]
            )
        )
        XCTAssertEqual(area.size, 22 * 22)
        for (point, isIn) in [(1.0, true), (5, false), (21, true), (15, false)] {
            XCTAssertEqual(area.contains((point, point)), isIn, "\(point)")
        }
    }
}
