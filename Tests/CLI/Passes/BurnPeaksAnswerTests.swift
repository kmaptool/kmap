import XCTest

@testable import kmap

final class BurnPeaksAnswerTests: XCTestCase {
    private func said(_ report: BurnPeaks.Report, quiet: Bool = false) -> [String] {
        CLICapture.of { BurnPeaksAnswer(report: report).give(quiet: quiet) }.out
            .split(separator: "\n").map(String.init)
    }

    func testTheGainsAndTheRejectedAreListed() {
        var report = BurnPeaks.Report()
        report.raised = 3
        report.gains = [30, 1, 2]
        report.written = ["N42E001.hgt"]
        report.rejected = [(name: "", ele: 9000, terrain: nil, why: "too high")]
        let lines = said(report)
        XCTAssertTrue(lines.contains("  gain: median 2 m, mean 11.0 m, largest 30 m"))
        XCTAssertTrue(lines.contains("tiles written                : N42E001.hgt"))
        XCTAssertEqual(
            lines.last?.split(separator: " ").joined(separator: " "),
            "rejected (unnamed) ele 9000 terrain n/a too high"
        )
        XCTAssertEqual(
            said(report, quiet: true),
            ["3 summit height(s) written into 1 tile(s), 1 rejected as bad OSM"]
        )
    }

    func testARunThatRaisedNothingHasNoGain() {
        let lines = said(BurnPeaks.Report())
        XCTAssertFalse(lines.contains { $0.contains("gain") })
        XCTAssertEqual(lines.last, "tiles written                : none")
    }
}
