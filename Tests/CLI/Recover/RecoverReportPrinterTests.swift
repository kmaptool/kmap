import XCTest

@testable import kmap

final class RecoverReportPrinterTests: XCTestCase {
    func testTheFrameAndEachCodeGetALine() {
        var report = RecoveryReport()
        report.frame = BBox(minLon: 20, minLat: 54, maxLon: 23, maxLat: 56)
        report.extracts = [URL(fileURLWithPath: "/x/kaliningrad.osm.pbf")]
        report.elements = 1234
        let printed = CLICapture.of {
            RecoverReportPrinter.printRecovery(
                report,
                ordered: [outcome(0x0a, .resolved, meaning: "highway=track"), outcome(0x10e0b, .noRule)]
            )
        }.out
        let lines = printed.components(separatedBy: "\n")
        XCTAssertTrue(lines.contains("frame     \(report.frame.display)"))
        XCTAssertTrue(lines.contains("extracts  kaliningrad.osm.pbf"))
        XCTAssertTrue(lines.contains("elements  1234"))
        XCTAssertTrue(
            lines.contains("L 0x0000a  resolved       witnesses=7/9 \(outcome(0x0a, .resolved).zooms!)  highway=track")
        )
        XCTAssertTrue(lines.contains("L 0x10e0b  no-rule        witnesses=7/9 \(outcome(0x0a, .resolved).zooms!)"))
    }

    func testAContestedNumberNamesTheWinnerAndItsRivals() {
        var report = RecoveryReport()
        report.contested = [
            port(
                0x0a,
                meaning: "highway=track",
                rivals: [PortRival(theirs: 0x07, meaning: "highway=service", witnesses: 5)]
            )
        ]
        let printed = CLICapture.of { RecoverReportPrinter.printLeftovers(report) }.out
        XCTAssertTrue(
            printed.contains("  line     0xa  highway=track <- 0xa (12)  over  highway=service <- 0x7 (5)")
        )
        XCTAssertFalse(printed.contains("without a code in the kmap rules"))
    }

    func testTheUncoveredListStopsAt40AndSaysHowManyMore() {
        var report = RecoveryReport()
        report.uncovered = (0..<43).map { port(0x100 + $0, meaning: "tag=\($0)") }
        let printed = CLICapture.of { RecoverReportPrinter.printLeftovers(report) }.out
        XCTAssertTrue(printed.contains("drawn by the style of the map, without a code in the kmap rules:"))
        XCTAssertTrue(printed.contains("tag=39 — 12 seen"))
        XCTAssertFalse(printed.contains("tag=40 "))
        XCTAssertTrue(printed.contains("  … and 3 more"))
    }

    func testNothingLeftOverPrintsNothing() {
        XCTAssertEqual(CLICapture.of { RecoverReportPrinter.printLeftovers(RecoveryReport()) }.out, "")
    }

    private func outcome(_ type: Int, _ status: CodeStatus, meaning: String = "") -> CodeOutcome {
        CodeOutcome(
            kind: .line,
            type: type,
            witnesses: 7,
            elements: 9,
            unmatched: 1,
            ambiguous: 1,
            meaning: meaning,
            status: status,
            resolutions: [20: 3, 22: 4]
        )
    }

    private func port(_ theirs: Int, meaning: String, rivals: [PortRival] = []) -> PortedCode {
        PortedCode(ours: 0x0a, theirs: theirs, kind: .line, meaning: meaning, witnesses: 12, rivals: rivals)
    }
}
