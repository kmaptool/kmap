import XCTest

@testable import kmap

final class NearNodeSearchTests: RepairPlannerTestCase {
    private func nodes(_ network: RoadNetwork) -> [NearNode] {
        NearNodeSearch(network: network, bands: RoadBand.all(of: network)).nodes()
    }

    private func pairs(_ network: RoadNetwork) -> [[Int]] {
        nodes(network).map {
            [$0.point, Int($0.line.way), Int($0.line.segment)]
        }
    }

    func testTheNearestSegmentOfALineIsFound() {
        let network = laid([[(-60, 0), (0, 0), (60, 0)], [(0, -60), (0, -0.04), (0, 60)]])
        XCTAssertEqual(pairs(network), [[1, 1, 4], [4, 0, 0]])
    }

    /// Lines of many cells in every direction, with nodes all along them.
    func testNoNodeOfALongLineIsMissed() {
        let ends: [(Double, Double)] = [
            (3000, 0), (0, 3000), (3000, 40), (40, 3000), (3000, 3000), (-3000, 1700), (700, -3000)
        ]
        for end in ends {
            var lines: [[(Double, Double)]] = [[(0, 0), end]]
            for i in 1..<200 {
                let part = Double(i) / 200, x = end.0 * part, y = end.1 * part
                lines.append([(x - 7, y + 5), (x, y), (x + 7, y + 6)])
            }
            for lat in [0.0, 45, -45, 78] {
                var network = laid(lines)
                network.lat = network.lat.map { $0 - 45 + lat }
                let found = nodes(network).filter {
                    $0.line.way == 0
                }
                let onTheLine = Set(found.map(\.point)).filter { $0 % 3 == 0 }
                XCTAssertEqual(onTheLine.count, 199, "\(end) \(lat)")
            }
        }
    }

    /// The points are in several bands then.
    func testNoneIsMissedAmongManyRoads() {
        var roads: [[(Double, Double)]] = [], crossings = 0
        for i in 0..<300 {
            for j in 0..<200 {
                let (x, y) = (Double(i) * 30, Double(j) * 30)
                roads.append([(x - 9, y), (x, y), (x + 9, y)])
                if (i + j) % 7 == 0 {
                    roads.append([(x, y - 9), (x, y + 9)])
                    crossings += 1
                }
            }
        }
        let found = nodes(laid(roads))
        XCTAssertEqual(found.count, crossings)
        XCTAssertEqual(found.map(\.point), found.map(\.point).sorted())
    }

    /// Each line is in the row south or north of its node, and some of the pairs are on the edge of
    /// a band.
    func testANodeAcrossTheEdgeOfARowIsFound() {
        var roads: [[(Double, Double)]] = []
        for row in 0..<200 {
            let edge = Double(row) * 0.0004 / metre
            for i in 0..<300 {
                let x = Double(i) * 30, side = i % 2 == 0 ? 1.0 : -1
                roads += [
                    [(x, edge - side * 0.02), (x + 9, edge - side * 0.02)],
                    [(x + 2, edge + side * 9), (x + 4, edge + side * 0.02)]
                ]
            }
        }
        XCTAssertEqual(nodes(laid(roads)).count, roads.count / 2)
    }

    func testAnEmptyNetworkHasNone() {
        XCTAssertEqual(pairs(RoadNetwork()), [])
    }

    func testTheSearchStopsWhenAsked() {
        let line = (0..<2000).map { (Double($0), 0.0) }
        let network = laid([line, [(5, 0), (5, 9)]])
        let bands = RoadBand.all(of: network)
        XCTAssertFalse(NearNodeSearch(network: network, bands: bands).nodes().isEmpty)
        XCTAssertTrue(NearNodeSearch(network: network, bands: bands) { true }.nodes().isEmpty)
    }
}
