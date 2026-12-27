import XCTest

@testable import kmap

/// A contour separates higher ground from lower, so every line closes or leaves the tile, and none
/// cross.
final class ContourTracerTests: XCTestCase {
    /// By rows, the north edge first, as in a .hgt.
    private func grid(_ rows: [[Int]], lat: Int = 44, lon: Int = 33) -> ContourGrid {
        let n = rows.count
        var samples: [Int16] = []
        samples.reserveCapacity(n * n)
        for row in rows {
            XCTAssertEqual(row.count, n, "the grid must be square")
            samples.append(contentsOf: row.map { Int16($0) })
        }
        return ContourGrid(samples: samples, n: n, lat: lat, lon: lon)
    }

    private func trace(
        _ rows: [[Int]],
        step: Int = 10,
        clip: BBox? = nil
    ) -> [ContourLine] {
        var tracer = ContourTracer(grid: grid(rows), step: step)
        tracer.clip = clip
        return tracer.trace()
    }

    func testAStepOfNothingTracesNothingRatherThanTrapping() {
        XCTAssertTrue(trace([[0, 50], [50, 100]], step: 0).isEmpty)
        XCTAssertTrue(trace([[0, 50], [50, 100]], step: -10).isEmpty)
    }

    func testFlatGroundHasNoContours() {
        XCTAssertTrue(trace([[10, 10], [10, 10]]).isEmpty)
        XCTAssertTrue(trace([[7, 7, 7], [7, 7, 7], [7, 7, 7]]).isEmpty)
    }

    func testASlopeCrossingOneLevelGivesOneLine() {
        // The ground rises from 5 to 15, so the 10 m contour is in it.
        let lines = trace([[5, 15], [5, 15]])
        XCTAssertEqual(lines.count, 1)
        XCTAssertEqual(lines[0].elevation, 10)
        XCTAssertEqual(lines[0].points.count, 2)
    }

    func testALevelIsCrossedWhereTheSampleSitsExactlyOnIt() {
        // A sample on the level counts as a crossing.
        let lines = trace([[0, 1], [0, 1]], step: 10)
        XCTAssertEqual(lines.count, 1)
        XCTAssertEqual(lines[0].elevation, 0)
    }

    func testEveryLevelTheGroundReachesIsTraced() {
        // 0 to 45 by a step of 10: levels 0, 10, 20, 30 and 40.
        let lines = trace([[0, 15, 45], [0, 15, 45], [0, 15, 45]], step: 10)
        XCTAssertEqual(Set(lines.map(\.elevation)), [0, 10, 20, 30, 40])
    }

    func testNoLevelIsTracedOutsideTheGroundsOwnRange() {
        let lines = trace([[12, 18], [12, 18]], step: 10)
        XCTAssertEqual(Set(lines.map(\.elevation)), [])  // nothing between 12 and 18
        let crossing = trace([[8, 18], [8, 18]], step: 10)
        XCTAssertEqual(Set(crossing.map(\.elevation)), [10])
    }

    func testAHillGivesAClosedRing() {
        let lines = trace(
            [
                [0, 0, 0, 0, 0],
                [0, 5, 5, 5, 0],
                [0, 5, 30, 5, 0],
                [0, 5, 5, 5, 0],
                [0, 0, 0, 0, 0]
            ],
            step: 10
        )
        XCTAssertFalse(lines.isEmpty)
        for line in lines {
            XCTAssertTrue(line.closed, "a ring inside the tile must close")
            XCTAssertEqual(line.points.first?.lat, line.points.last?.lat)
            XCTAssertEqual(line.points.first?.lon, line.points.last?.lon)
        }
    }

    func testALineLeavingTheTileIsOpen() {
        // 0 m along the western samples and 10 m on the slope. Both run off the northern and
        // southern edges.
        let lines = trace([[0, 20], [0, 20]], step: 10)
        XCTAssertEqual(Set(lines.map(\.elevation)), [0, 10])
        XCTAssertTrue(lines.allSatisfy { !$0.closed })
    }

    func testACellWithAVoidIsNotTraced() {
        // Ground and nodata would make a cliff.
        let lines = trace([[0, 20], [-32768, 20]], step: 10)
        XCTAssertTrue(lines.isEmpty)
    }

    func testGroundBesideAVoidIsStillTraced() {
        let lines = trace(
            [
                [-32768, -32768, -32768],
                [-32768, 0, 20],
                [-32768, 0, 20]
            ],
            step: 10
        )
        // 0 m is along the samples on it, 10 m on the slope. Nothing is above 20.
        XCTAssertEqual(Set(lines.map(\.elevation)), [0, 10])
    }

    /// Which 2 corners are cut off is decided by the mean of the cell, as in contourpy.
    func testASaddleIsolatesTheLowCornersBelowTheMiddleAndTheHighOnesAbove() {
        // By latitude and longitude from the south-west corner.
        let low: Set<[Int]> = [[1, 1], [0, 0]], high: Set<[Int]> = [[1, 0], [0, 1]]
        for (level, corners) in [(4, low), (5, high), (6, high)] {
            let lines = trace([[10, 0], [0, 10]], step: level).filter { $0.elevation == level }
            let cut = lines.map { line -> [Int] in
                let lat = line.points.reduce(0) { $0 + $1.lat - 44 } / Double(line.points.count)
                let lon = line.points.reduce(0) { $0 + $1.lon - 33 } / Double(line.points.count)
                return [Int(lat.rounded()), Int(lon.rounded())]
            }
            XCTAssertEqual(lines.count, 2, "level \(level)")
            XCTAssertEqual(Set(cut), corners, "level \(level)")
        }
    }

    /// The most saddles there can be: both links of every crossing are used.
    func testEveryCellASaddleStillJoinsEachCrossingAtMostTwice() {
        // A checkerboard: every cell is a saddle at level 5.
        var rows: [[Int]] = []
        for row in 0..<9 {
            rows.append((0..<9).map { column in (row + column) % 2 == 0 ? 10 : 0 })
        }
        let lines = trace(rows, step: 5).filter { $0.elevation == 5 }
        XCTAssertFalse(lines.isEmpty)
        for line in lines {
            XCTAssertGreaterThanOrEqual(line.points.count, 2)
        }
    }

    /// The order decides the node ids of the file: loose ends before rings, each by the edge where
    /// the walk starts.
    func testLooseEndsAreWalkedBeforeRings() {
        // At level 10 a peak in the north has a ring, and a wall along the south edge has a line
        // that leaves the tile.
        var rows = [[Int]](repeating: [Int](repeating: 0, count: 5), count: 5)
        rows[1][3] = 20
        rows[4] = [20, 20, 20, 20, 20]
        let lines = trace(rows, step: 10).filter { $0.elevation == 10 }
        XCTAssertEqual(lines.count, 2)
        XCTAssertFalse(lines[0].closed, "the open line comes first")
        XCTAssertTrue(lines[1].closed)
    }

    func testTwoRingsComeOutWestToEast() {
        var rows = [[Int]](repeating: [Int](repeating: 0, count: 7), count: 7)
        rows[3][1] = 20
        rows[3][5] = 20
        let lines = trace(rows, step: 10).filter { $0.elevation == 10 }
        XCTAssertEqual(lines.count, 2)
        XCTAssertTrue(lines[0].closed)
        XCTAssertTrue(lines[1].closed)
        let west = lines[0].points.map(\.lon).max() ?? 0
        let east = lines[1].points.map(\.lon).min() ?? 0
        XCTAssertLessThan(west, east, "the western ring is written first")
    }

    func testGroundOutsideTheClipIsNotTraced() {
        let rows = [[0, 0, 20], [0, 0, 20], [0, 0, 20]]
        let whole = trace(rows, step: 10)
        XCTAssertFalse(whole.isEmpty)
        // Only the flat western half.
        let clipped = trace(
            rows,
            step: 10,
            clip: BBox(minLon: 33.0, minLat: 44.0, maxLon: 33.4, maxLat: 45.0)
        )
        XCTAssertTrue(clipped.isEmpty)
    }

    func testAClipCoveringEverythingChangesNothing() {
        let rows = [[0, 10, 20], [0, 10, 20], [0, 10, 20]]
        let whole = trace(rows, step: 10)
        let clipped = trace(
            rows,
            step: 10,
            clip: BBox(minLon: 33.0, minLat: 44.0, maxLon: 34.0, maxLat: 45.0)
        )
        XCTAssertEqual(whole.count, clipped.count)
        XCTAssertEqual(whole.map(\.elevation).sorted(), clipped.map(\.elevation).sorted())
        for (a, b) in zip(whole, clipped) {
            XCTAssertEqual(a.points.count, b.points.count)
        }
    }

    func testAClipOutsideTheTileTracesNothing() {
        let lines = trace(
            [[0, 20], [0, 20]],
            step: 10,
            clip: BBox(minLon: 10, minLat: 10, maxLon: 11, maxLat: 11)
        )
        XCTAssertTrue(lines.isEmpty)
    }

    func testEveryPointOfEveryLineIsInsideTheTile() {
        let lines = trace(
            [
                [0, 10, 20, 30],
                [5, 15, 25, 35],
                [10, 20, 30, 40],
                [15, 25, 35, 45]
            ],
            step: 10
        )
        XCTAssertFalse(lines.isEmpty)
        for line in lines {
            for point in line.points {
                XCTAssertGreaterThanOrEqual(point.lat, 44)
                XCTAssertLessThanOrEqual(point.lat, 45)
                XCTAssertGreaterThanOrEqual(point.lon, 33)
                XCTAssertLessThanOrEqual(point.lon, 34)
            }
        }
    }

    func testNoLineRepeatsAPointItJustPassed() {
        // A crossing in a node of the grid is on 2 edges, so it may come twice in a row.
        let lines = trace(
            [
                [0, 10, 20],
                [10, 20, 30],
                [20, 30, 40]
            ],
            step: 10
        )
        for line in lines {
            for i in 1..<line.points.count {
                XCTAssertFalse(
                    line.points[i].lat == line.points[i - 1].lat
                        && line.points[i].lon == line.points[i - 1].lon,
                    "a point repeats at \(line.elevation) m"
                )
            }
        }
    }

    func testEveryLineHasAtLeastTwoPoints() {
        let lines = trace(
            [
                [0, 10, 20],
                [10, 20, 30],
                [20, 30, 40]
            ],
            step: 10
        )
        for line in lines {
            XCTAssertGreaterThanOrEqual(line.points.count, 2)
        }
    }

    /// They are the memory of a cell.
    func testTheCrossingsAreThePointsBeforeTheTidying() {
        var random = SplitMix64(state: 3)
        for step in [1, 7, 20] {
            let rows = (0..<30).map { _ in (0..<30).map { _ in Int.random(in: -60...300, using: &random) } }
            var tracer = ContourTracer(grid: grid(rows), step: step)
            tracer.tidy = false
            let lines = tracer.trace()
            // A closed line has its first point twice.
            let points = lines.reduce(0) { $0 + $1.points.count - ($1.closed ? 1 : 0) }
            XCTAssertEqual(tracer.crossings(), points)
        }
        var rows = [[Int]](repeating: [Int](repeating: 100, count: 9), count: 9)
        rows[4][4] = -32768
        XCTAssertEqual(ContourTracer(grid: grid(rows), step: 10).crossings(), 0, "beside a void")
    }

    /// A few more than traced: 1 sample more each way is counted.
    func testTheCrossingsOfAClipAreThoseOfItsBox() {
        var random = SplitMix64(state: 7)
        let rows = (0..<41).map { _ in (0..<41).map { _ in Int.random(in: -60...300, using: &random) } }
        var tracer = ContourTracer(grid: grid(rows), step: 20)
        tracer.tidy = false
        let whole = tracer.crossings()
        tracer.clip = BBox(minLon: 33.3, minLat: 44.4, maxLon: 33.7, maxLat: 44.6)
        let points = tracer.trace().reduce(0) { $0 + $1.points.count - ($1.closed ? 1 : 0) }
        XCTAssertGreaterThan(points, 0)
        XCTAssertGreaterThanOrEqual(tracer.crossings(), points)
        XCTAssertLessThan(tracer.crossings(), whole / 5)
    }

    /// Each cell is traced apart.
    func testContoursMeetAtTheSeamOf2Cells() {
        var random = SplitMix64(state: 11)
        for _ in 0..<50 {
            let rows = (0..<17).map { _ in (0..<9).map { _ in Int.random(in: 0...90, using: &random) } }
            let north = ContourTracer(grid: grid(Array(rows[0...8]), lat: 45), step: 10).trace()
            let south = ContourTracer(grid: grid(Array(rows[8...16]), lat: 44), step: 10).trace()
            func ends(_ lines: [ContourLine]) -> Set<[Double]> {
                var ends: Set<[Double]> = []
                for line in lines where !line.closed {
                    for point in [line.points[0], line.points[line.points.count - 1]] where point.lat == 45 {
                        ends.insert([Double(line.elevation), point.lon])
                    }
                }
                return ends
            }
            // A line may only touch the seam in a sample.
            func between(_ ends: Set<[Double]>) -> Set<[Double]> {
                ends.filter { ($0[1] * 8).rounded() != $0[1] * 8 }
            }
            XCTAssertFalse(between(ends(north)).isEmpty)
            XCTAssertEqual(between(ends(north)), between(ends(south)))
        }
    }

    /// 1 sample at the level in higher ground, or 2 side by side, enclose nothing.
    func testAHollowWithoutGroundHasNoLine() {
        func hollow(_ low: Int...) -> [[Int]] {
            (0..<4).map { row in (0..<4).map { column in low.contains(row * 4 + column) ? 5 : 9 } }
        }
        XCTAssertTrue(trace(hollow(5), step: 5).isEmpty)
        XCTAssertTrue(trace(hollow(5, 6), step: 5).isEmpty)
        XCTAssertEqual(trace(hollow(5, 6, 9), step: 5).count, 1)
    }

    /// Samples at the level in higher ground, in a row that ends at lower ground.
    func testNoLineGoesThereAndBack() {
        var random = SplitMix64(state: 7), folds = 0
        for _ in 0..<200 {
            let rows = (0..<9).map { _ in (0..<9).map { _ in Int.random(in: 1...4, using: &random) * 5 } }
            var raw = ContourTracer(grid: grid(rows), step: 5)
            raw.tidy = false
            folds += raw.trace().reduce(0) { $0 + self.folds(in: $1) }
            for line in trace(rows, step: 5) {
                XCTAssertEqual(self.folds(in: line), 0)
                XCTAssertTrue(!line.closed || line.points[0] == line.points[line.points.count - 1])
            }
        }
        XCTAssertGreaterThan(folds, 0)
    }

    private func folds(in line: ContourLine) -> Int {
        zip(line.points, line.points.dropFirst(2)).filter { $0 == $1 }.count
    }
}
