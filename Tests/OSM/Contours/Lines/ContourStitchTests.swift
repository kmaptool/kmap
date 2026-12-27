import XCTest

@testable import kmap

final class ContourStitchTests: XCTestCase {
    /// The points of a line over the first row, by their longitudes in cells.
    private func longitudes(_ places: [Double]) -> [Double] {
        let grid = ContourGrid(samples: [Int16](repeating: 0, count: 25), n: 5, lat: 44, lon: 33)
        let edges = ContourEdges(n: 5)
        var level = ContourLevel(width: 5)
        let ids = places.map { place in
            level.east(
                row: 0,
                column: Int(place),
                key: edges.key(0, Int(place), south: false),
                at: place - place.rounded(.down)
            )
        }
        for (a, b) in zip(ids, ids.dropFirst()) { level.join(a, b) }
        let lines = ContourStitch(grid: grid, tidy: true, flatness: ContourTracer.defaultFlatness)
            .lines(of: level, elevation: 10)
        return lines.flatMap { $0.points.map { ($0.lon - 33) * 4 } }
    }

    /// There and back between 2 crossings is no ring.
    func testARingHas3Places() {
        let grid = ContourGrid(samples: [Int16](repeating: 0, count: 25), n: 5, lat: 44, lon: 33)
        let edges = ContourEdges(n: 5)
        for count in 2...3 {
            var level = ContourLevel(width: 5)
            let ids = (0..<count).map { level.east(row: 0, column: $0, key: edges.key(0, $0, south: false), at: 0.5) }
            for (a, b) in zip(ids, ids.dropFirst() + ids.prefix(1)) { level.join(a, b) }
            let lines = ContourStitch(grid: grid, tidy: false, flatness: 0).lines(of: level, elevation: 10)
            XCTAssertEqual(lines.map(\.points.count), count == 3 ? [4] : [])
        }
    }

    func testTheMiddleOfAStraightRunIsDropped() {
        XCTAssertEqual(longitudes([0.5, 1.5, 2.5, 3.5]), [0.5, 3.5])
    }

    func testTheTipOfASpikeIsKept() {
        XCTAssertEqual(longitudes([0.5, 3.5, 1.5]), [0.5, 3.5, 1.5])
    }
}
