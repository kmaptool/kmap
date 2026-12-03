import XCTest

@testable import kmap

final class DensityTableTests: XCTestCase {
    private func density(_ cells: [(lat: Int32, lon: Int32, count: Int)]) -> DensityTable {
        var density = NodeDensity()
        for cell in cells {
            for _ in 0..<cell.count {
                density.node(
                    id: 1,
                    lat: MapUnits.degrees(cell.lat << 11) + 0.001,
                    lon: MapUnits.degrees(cell.lon << 11) + 0.001,
                    tags: [],
                    block: OSMBlock()
                )
            }
        }
        return DensityTable(density)
    }

    func testDensityCountsWhatFallsInARectangle() {
        let d = density([(0, 0, 5), (0, 1, 7), (3, 3, 11)])
        XCTAssertEqual(d.total, 23)
        XCTAssertEqual(
            d.count(
                GridRect(
                    minLat: 0,
                    minLon: 0,
                    maxLat: 1,
                    maxLon: 2
                )
            ),
            12
        )
        XCTAssertEqual(
            d.count(
                GridRect(
                    minLat: 3,
                    minLon: 3,
                    maxLat: 4,
                    maxLon: 4
                )
            ),
            11
        )
        XCTAssertEqual(
            d.count(
                GridRect(
                    minLat: 10,
                    minLon: 10,
                    maxLat: 20,
                    maxLon: 20
                )
            ),
            0
        )
    }

    func testTheBoundsAreTheCellsThatHoldSomething() {
        let d = density([(5, 7, 1), (9, 2, 1)])
        let bounds = d.occupied
        XCTAssertEqual(bounds.minLat, 5)
        XCTAssertEqual(bounds.maxLat, 10)
        XCTAssertEqual(bounds.minLon, 2)
        XCTAssertEqual(bounds.maxLon, 8)
    }

    func testTheWidestGapIsTheFirstOfEqualsOnEitherAxis() {
        let d = density([(0, 0, 1), (0, 4, 1), (0, 8, 1), (6, 0, 1)])
        XCTAssertEqual(d.widestGap(in: d.occupied, along: .lon), 1..<4)
        XCTAssertEqual(d.widestGap(in: d.occupied, along: .lat), 1..<6)
    }

    func testNoNodesCountToNothing() {
        let empty = density([])
        XCTAssertEqual(empty.total, 0)
        XCTAssertEqual(empty.count(GridRect(minLat: -5, minLon: -5, maxLat: 5, maxLon: 5)), 0)
        XCTAssertTrue(empty.widestGap(in: empty.occupied, along: .lat).isEmpty)
    }

    func testATableOfOnePartKnowsNothingOfTheOthers() {
        var nodes = NodeDensity()
        for (lat, lon) in [(0, 0), (3, 2), (0, 500)] as [(Int32, Int32)] {
            nodes.node(
                id: 1,
                lat: MapUnits.degrees(lat << 11) + 0.001,
                lon: MapUnits.degrees(lon << 11) + 0.001,
                tags: [],
                block: OSMBlock()
            )
        }
        let boxes = [
            GridRect(minLat: 0, minLon: 0, maxLat: 9, maxLon: 9),
            GridRect(minLat: 0, minLon: 490, maxLat: 9, maxLon: 510)
        ]
        let tables = GroundPart.parts(of: boxes).map { DensityTable(nodes, in: $0) }
        XCTAssertEqual(tables.map(\.total), [2, 1])
        XCTAssertEqual(
            tables.map(\.occupied),
            [
                GridRect(minLat: 0, minLon: 0, maxLat: 4, maxLon: 3),
                GridRect(minLat: 0, minLon: 500, maxLat: 1, maxLon: 501)
            ]
        )
    }
}
