import XCTest

@testable import kmap

final class ContourDiagnosticsTests: XCTestCase {
    private let degree = GroundMetres.perDegree

    /// On the equator a degree is as long both ways.
    private let lines = [
        ContourLine(elevation: 20, points: [(0, 0), (0, 1), (0, 2)], closed: false),
        ContourLine(elevation: 10, points: [(0, 0), (1, 0)], closed: true),
        ContourLine(elevation: 20, points: [(0, 5), (0, 6)], closed: true)
    ]

    private func diagnostics(_ lines: [ContourLine]) -> ContourDiagnostics {
        ContourDiagnostics(
            lines: lines,
            tracer: ContourTracer(
                grid: ContourGrid(samples: [0, 10, 20, 30, 45, 50, 60, 70, 80], n: 3, lat: 0, lon: 0),
                step: 10
            )
        )
    }

    private func reported(_ report: () -> JSONValue) -> (out: String, data: JSONValue) {
        var data = JSONValue.null
        let out = CLICapture.of { data = report() }.out
        return (out, data)
    }

    func testLengthsAddUpPerElevation() {
        let made = reported(diagnostics(lines).reportLengths)
        XCTAssertEqual(
            made.out,
            String(format: "LEN 10 %.1f\n", degree) + String(format: "LEN 20 %.1f\n", degree * 3)
        )
        XCTAssertEqual(
            made.data,
            [
                ["elevation": .int(10), "metres": .double(degree)],
                ["elevation": .int(20), "metres": .double(degree * 3)]
            ]
        )
    }

    func testLinesAndClosedOnesArePerElevation() {
        let made = reported(diagnostics(lines).reportPerLevel)
        XCTAssertEqual(made.out, "  10 m: 1 1\n  20 m: 2 1\n")
        XCTAssertEqual(
            made.data,
            [
                ["elevation": .int(10), "lines": .int(1), "closed": .int(1)],
                ["elevation": .int(20), "lines": .int(2), "closed": .int(1)]
            ]
        )
    }

    func testAPointInsideAStraightRunIsCollinear() {
        let bent = ContourLine(elevation: 5, points: [(0, 0), (0, 1), (1, 1)], closed: false)
        let made = reported(diagnostics(lines + [bent]).reportCollinearity)
        XCTAssertTrue(made.out.hasPrefix("2 triple(s), 1 collinear (50.00%); segment median"), made.out)
        guard case .object(let fields) = made.data else { return XCTFail("no data") }
        XCTAssertEqual(fields["triples"], .int(2))
        XCTAssertEqual(fields["collinear"], .int(1))
        XCTAssertEqual(fields["medianMetres"], .double(degree))
        let none = reported(diagnostics([]).reportCollinearity)
        XCTAssertEqual(none.out, "no segments to measure\n")
        XCTAssertEqual(none.data, .null)
    }

    /// Its contours are straight, so the tidying moves nothing.
    func testOnAPlaneTheTidyingCostsNothing() {
        let plane = ContourDiagnostics(
            lines: [],
            tracer: ContourTracer(
                grid: ContourGrid(samples: (0..<25).map { Int16($0 / 5 * 10 + $0 % 5) }, n: 5, lat: 0, lon: 0),
                step: 7,
                flatness: 1
            )
        )
        let made = reported(plane.reportDeviation)
        guard case .double(let worst) = made.data else { return XCTFail("no data") }
        XCTAssertLessThan(worst, 1e-12)
        XCTAssertTrue(made.out.hasPrefix("largest deviation of a removed point: "), made.out)
    }

    func testThePathsAreWrittenPointByPoint() throws {
        let file = try scratchFolder().appendingPathComponent("p.txt")
        try diagnostics([lines[1]]).dumpPaths(to: file)
        XCTAssertEqual(
            try String(contentsOf: file, encoding: .utf8),
            "10 0.0000000000 0.0000000000 1.0000000000 0.0000000000\n"
        )
    }

    /// A dome, whose contours bend.
    func testTheDeviationGrowsWithTheFlatness() {
        let samples = (0..<81).map { index -> Int16 in
            let y = index / 9 - 4, x = index % 9 - 4
            return Int16(400 - 10 * (x * x + y * y))
        }
        func deviation(_ flatness: Double, tidy: Bool = true) -> Double {
            let dome = ContourDiagnostics(
                lines: [],
                tracer: ContourTracer(
                    grid: ContourGrid(samples: samples, n: 9, lat: 0, lon: 0),
                    step: 35,
                    tidy: tidy,
                    flatness: flatness
                )
            )
            guard case .double(let worst) = reported(dome.reportDeviation).data else { return -1 }
            return worst
        }
        XCTAssertEqual(deviation(0), 0)
        XCTAssertGreaterThan(deviation(0.1), 0.001)
        XCTAssertLessThan(deviation(0.01), 0.01)
        XCTAssertEqual(deviation(0.1, tidy: false), deviation(0.1), "of lines shown as traced")
    }
}
