import XCTest

@testable import kmap

final class PointGridTests: XCTestCase {
    /// By the box of the segment, and at any place of the earth.
    func testThePointsNearASegmentAreFound() {
        var random = SplitMix64(state: 5)
        let margin = FineCells.margin(20, at: 60), corners = [(44.5, 34.1), (-60, -179.99), (59.9, 0)]
        for (lat, lon) in corners {
            func place() -> SIMD2<Double> {
                SIMD2(
                    lat + Double.random(in: 0...0.01, using: &random),
                    lon + Double.random(in: 0...0.01, using: &random)
                )
            }
            let places = (0..<500).map { _ in place() }
            let grid = PointGrid(places.enumerated().map { (Int32($0.offset), $0.element) })
            let rows = FineCells.row(lat - 1)...FineCells.row(lat + 1)
            for _ in 0..<50 {
                let from = place(), to = place()
                var found = Set<Int>()
                grid.each(by: GroundSegment(from: from, to: to, margin: margin), in: rows) { found.insert($0) }
                let near = places.indices.filter { isNear(places[$0], from, to, margin) }
                XCTAssertEqual(near.filter { !found.contains($0) }, [])
            }
        }
    }

    /// Else the search would run through the cells of the whole earth.
    func testTheMarginEndsAtAPole() {
        for lat in [90.0, -90, 89.999999] { XCTAssertLessThan(FineCells.margin(1, at: lat).y, 0.1) }
        XCTAssertEqual(FineCells.margin(1, at: 0).y, 1 / GroundMetres.perLonDegree(at: 0), accuracy: 1e-12)
    }

    func testAGridOfNoPointsIsEmpty() {
        let place = SIMD2(1.0, 1.0), segment = GroundSegment(from: place, to: place, margin: SIMD2(0.1, 0.1))
        PointGrid([]).each(by: segment, in: FineCells.row(0)...FineCells.row(2)) { _ in XCTFail("no points") }
    }

    /// Nearer to the segment than half the margin each way.
    private func isNear(
        _ place: SIMD2<Double>,
        _ from: SIMD2<Double>,
        _ to: SIMD2<Double>,
        _ margin: SIMD2<Double>
    ) -> Bool {
        let line = (to - from) / margin, offset = (place - from) / margin
        let along = min(max((offset * line).sum() / (line * line).sum(), 0), 1)
        let away = offset - line * along
        return (away * away).sum() < 0.25
    }
}
