import XCTest

@testable import kmap

final class RoadCrossingSearchTests: RepairPlannerTestCase {
    private func pairs(_ network: RoadNetwork) -> [[Int32]] {
        RoadCrossingSearch(network: network, bands: RoadBand.all(of: network)).crossings()
            .map { [$0.first.segment, $0.other.segment] }
    }

    private let plus: [[(Double, Double)]] = [[(-60, 0), (60, 0)], [(20, 60), (20, 40), (20, -60), (-60, -50)]]

    func testAPlaceWhereTheLinesPassIsFound() throws {
        let network = laid(plus)
        XCTAssertEqual(pairs(network), [[0, 3]])
        let found = RoadCrossingSearch(network: network, bands: RoadBand.all(of: network)).crossings()
        let place = metres(try XCTUnwrap(found.first).place)
        XCTAssertEqual(place.east, 20, accuracy: 0.001)
        XCTAssertEqual(place.north, 0, accuracy: 0.001)
    }

    func testRoadsThatOnlyTouchDoNotCross() {
        XCTAssertEqual(pairs(laid([[(-60, 0), (60, 0)], [(0, 0), (0, 60)]])), [])
        XCTAssertEqual(pairs(laid([[(-60, 0), (60, 0)], [(-60, 0), (60, 0)]])), [])
    }

    func testARoadDoesNotCrossItself() {
        XCTAssertEqual(pairs(laid([[(-60, 0), (60, 0), (0, 60), (0, -60)]])), [])
    }

    func testOnlyPlainRoadsCross() {
        for isPlain in [[true, false], [false, true]] {
            var network = laid(plus)
            network.isPlain = isPlain
            XCTAssertEqual(pairs(network), [])
        }
    }

    /// The segments are in many cells and bands, of any latitude and round 180 deg.
    func testEveryCrossingOfAGridIsFoundOnce() {
        var lines: [[(Double, Double)]] = []
        for i in 0..<100 {
            let at = Double(i) * 41
            let steps = (0...60).map(Double.init)
            lines.append(steps.map { (step: Double) -> (Double, Double) in (step * 71 - 3.3, at + step * 0.7) })
            lines.append([(at, -9), (at + 300, 4300)])
        }
        for (lat, lon) in [(0.0, 0.0), (45, 33), (-45, 179.99), (70, -179.99)] {
            var network = laid(lines)
            network.lat = network.lat.map { $0 - 45 + lat }
            network.lon = network.lon.map { $0 - 33 + lon }
            XCTAssertEqual(pairs(network).count, crossings(of: network), "\(lat)")
        }
    }

    /// Each segment with each of the others.
    private func crossings(of network: RoadNetwork) -> Int {
        func place(_ point: Int) -> (lat: Double, lon: Double) { (network.lat[point], network.lon[point]) }
        var count = 0
        for one in 0..<network.wayCount {
            for other in one + 1..<network.wayCount {
                for a in network.points(of: one).dropLast() {
                    for c in network.points(of: other).dropLast()
                    where SegmentCrossing.place(place(a), place(a + 1), place(c), place(c + 1)) != nil { count += 1 }
                }
            }
        }
        return count
    }

    /// All the lines are in 1 cell.
    func testTheSearchStopsWhenAsked() {
        let network = laid(
            (0..<2100).map { at in
                let angle = Double(at) / 2100 * .pi
                return [(-cos(angle), -sin(angle)), (cos(angle), sin(angle))]
            }
        )
        let search = RoadCrossingSearch(network: network, bands: RoadBand.all(of: network)) { true }
        XCTAssertTrue(search.crossings().isEmpty)
    }
}
