import XCTest

@testable import kmap

final class ContourDegreesTests: XCTestCase {
    /// Traced apart, the strip both hold would be drawn by each.
    func testRegionsThatShareADegreeShareItsCell() {
        let west = region("west", box(34.1, 44.1, 34.5, 44.5)), east = region("east", box(34.4, 44.2, 34.9, 44.8))
        let within = region("within", box(34.3, 44.3, 34.4, 44.4))
        for order in [[west, east, within], [within, east, west]] {
            let cells = ContourDegrees.of(order, fallback: .empty)
            XCTAssertEqual(cells.count, 1)
            XCTAssertEqual(cells[0].minLon, 34.08, accuracy: 1e-9)
            XCTAssertEqual(cells[0].maxLon, 34.92, accuracy: 1e-9)
            XCTAssertEqual(cells[0].minLat, 44.08, accuracy: 1e-9)
            XCTAssertEqual(cells[0].maxLat, 44.82, accuracy: 1e-9)
        }
    }

    func testACellEndsAtItsDegree() {
        let cells = ContourDegrees.of([region("wide", box(34.5, 44.2, 35.5, 44.8))], fallback: .empty)
        XCTAssertEqual(cells.map(\.minLon), [34.48, 35])
        XCTAssertEqual(cells.map(\.maxLon), [35, 35.52])
    }

    func testRegionsWithNoBoundsTakeTheWholeMap() {
        let nowhere = Region(id: "x", name: "x", parentID: nil, pbfURL: nil, bbox: .empty, boxes: [])
        XCTAssertEqual(ContourDegrees.of([nowhere], fallback: box(34.2, 44.2, 34.8, 44.8)).count, 1)
    }

    func testADegreeTwoRegionsShareIsOneContourCell() {
        let south = BBox(minLon: 30, minLat: 45.0, maxLon: 31, maxLat: 45.52)
        let north = BBox(minLon: 30, minLat: 45.28, maxLon: 31, maxLat: 46)
        let elsewhere = BBox(minLon: 31, minLat: 45, maxLon: 32, maxLat: 46)
        for order in [[south, north, elsewhere], [north, south, elsewhere]] {
            let cells = ContourDegrees.onePerDegree(order)
            XCTAssertEqual(cells.count, 2)
            XCTAssertEqual(cells.first?.minLat, 45.0)
            XCTAssertEqual(cells.first?.maxLat, 46)
        }
    }

    private func box(_ minLon: Double, _ minLat: Double, _ maxLon: Double, _ maxLat: Double) -> BBox {
        BBox(minLon: minLon, minLat: minLat, maxLon: maxLon, maxLat: maxLat)
    }

    private func region(_ id: String, _ box: BBox) -> Region {
        Region(id: id, name: id, parentID: nil, pbfURL: nil, bbox: box, boxes: [box])
    }
}
