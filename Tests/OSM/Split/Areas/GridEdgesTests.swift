import XCTest

@testable import kmap

final class GridEdgesTests: XCTestCase {
    func testEdgesThatDoNotCrossNeverComeTo() {
        var random = SplitMix64(state: 41)
        for _ in 0..<2000 {
            let lows = (0..<4).map { _ in Int32.random(in: -9000...9000, using: &random) }
            let highs = (0..<4).map { _ in Int32.random(in: -9000...9000, using: &random) }
            let edges = GridEdges(lows: lows, highs: highs)
            for low in lows {
                for high in highs where high <= low {
                    XCTAssertLessThanOrEqual(edges.snapped(high: high), edges.snapped(low: low), "\(high) \(low)")
                }
                if !highs.contains(where: { $0 <= low && $0 > low - MapUnits.grain }) {
                    XCTAssertLessThanOrEqual(edges.snapped(low: low), low, "nothing in its way")
                }
            }
        }
    }
}
