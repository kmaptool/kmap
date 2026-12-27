import XCTest

@testable import kmap

/// Which cells of elevation a region keeps.
final class OutlineRingTests: XCTestCase {
    /// Round (10, 50), a third of a degree each way.
    private let diamond = OutlineRing(points: [(10.0, 49.7), (10.3, 50.0), (10.0, 50.3), (9.7, 50.0), (10.0, 49.7)])

    private func cell(_ lon: Double, _ lat: Double, margin: Double = 0) -> BBox {
        BBox(minLon: lon - margin, minLat: lat - margin, maxLon: lon + 1 + margin, maxLat: lat + 1 + margin)
    }

    func testACellWithAPointOfTheRingIsTouched() {
        XCTAssertTrue(diamond.touches(cell(9.5, 49.5)), "the whole ring")
        XCTAssertTrue(diamond.touches(cell(9, 49)))
        XCTAssertTrue(diamond.touches(cell(10, 50)))
    }

    func testACellInsideAHugeRingIsTouched() {
        let country = OutlineRing(points: [(0, 40), (20, 40), (20, 60), (0, 60), (0, 40)])
        XCTAssertTrue(country.touches(cell(10, 50)))
    }

    func testACellBesideTheRingIsNot() {
        XCTAssertFalse(diamond.touches(cell(12, 50)), "2 degrees east")
        XCTAssertFalse(diamond.touches(cell(9.5, 52)), "2 degrees north")
    }

    /// No point of the ring is in the cell, and no corner of the cell in the ring.
    func testAnEdgeThatCutsACornerTouchesTheCell() {
        let sliver = OutlineRing(points: [(8, 51.05), (12, 50.55), (12, 50.6), (8, 51.1), (8, 51.05)])
        XCTAssertTrue(sliver.touches(cell(9, 50)))
    }

    func testARingThatEndsAt180DegIsOfOneSide() {
        let parts = OutlineRing(points: [(180, 0), (190, 0), (190, 10), (180, 10)]).sides()
        XCTAssertEqual(parts.map(\.box), [BBox(minLon: -180, minLat: 0, maxLon: -170, maxLat: 10)])
    }

    /// The westernmost point is on the edge of the cell.
    func testAMarginKeepsABorderAlongTheEdge() {
        XCTAssertTrue(diamond.touches(cell(8.7, 49.5, margin: 0.1)))
        XCTAssertFalse(diamond.touches(cell(8.5, 49.5, margin: 0.1)))
    }

    func testARingPast180DegIsCutThere() {
        func box(_ west: Double, _ east: Double) -> OutlineRing {
            OutlineRing(isHole: true, points: [(west, 0), (east, 0), (east, 10), (west, 10)])
        }
        func spans(_ ring: OutlineRing) -> [ClosedRange<Double>] {
            ring.sides().map { $0.box.minLon...$0.box.maxLon }
        }
        XCTAssertEqual(spans(box(170, 180)), [170...180])
        XCTAssertEqual(spans(box(170, 190)), [-180...(-170), 170...180])
        XCTAssertEqual(spans(box(-190, -170)), [-180...(-170), 170...180])
        XCTAssertEqual(spans(box(185, 190)), [-175...(-170)])
        XCTAssertTrue(box(170, 190).sides().allSatisfy(\.isHole))
        let slanted = OutlineRing(points: [(170, 0), (190, 10), (170, 10)]).sides()
        XCTAssertEqual(slanted[0].points.map(\.lat).min(), 5, "cut where its side passes 180 deg")
    }
}
