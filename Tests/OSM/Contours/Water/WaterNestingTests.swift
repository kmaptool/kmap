import XCTest

@testable import kmap

/// Squares in one another, each named by its half side.
final class WaterNestingTests: XCTestCase {
    private func nesting(_ rings: [Int64], islands: [Int64], at lon: Double = 0) -> WaterNesting {
        WaterNesting(rings: rings.map { [$0] }, islands: islands.map { [$0] }) { nodes in
            let half = Double(nodes[0]) / 100
            let corners = [(-half, -half), (-half, half), (half, half), (half, -half), (-half, -half)]
            return WaterRing(
                points: corners.flatMap { [Float($0.0), Float(MapUnits.nearSide(lon + $0.1, of: 0))] },
                part: .shore(1)
            )
        }
    }

    func testTheRingsAreShoresAndIslandsInTurn() {
        // The last ones are past 180, where the ring of the lake goes on or an island is alone.
        for lon in [0.0, 180, 180.1, 179.9, -179.9] {
            let found = nesting([5, 20, 10, 15], islands: [], at: lon)
            XCTAssertEqual(found.shores, [[20], [10]])
            XCTAssertEqual(found.unnamed, [[15], [5]])
        }
    }

    func testAShoreOnAnIslandIsALakeOnIt() {
        let found = nesting([20, 10], islands: [15])
        XCTAssertEqual(found.shores, [[20], [10]])
        XCTAssertEqual(found.unnamed, [])
    }

    /// The shore of its lake is not in the extract.
    func testAnIslandByItsRoleIsNeverAShore() {
        XCTAssertEqual(nesting([], islands: [20]).shores, [])
        XCTAssertEqual(nesting([5, 10], islands: [20]).shores, [[10]])
    }
}
