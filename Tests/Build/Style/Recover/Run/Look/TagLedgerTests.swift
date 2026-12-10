import XCTest

@testable import kmap

final class TagLedgerTests: XCTestCase {
    func testTheLedgerCountsEachMeaningPerCode() throws {
        var report = RecoveryReport()
        try TagLedger.tally(evidence(witnesses: 7), into: &report)
        XCTAssertEqual(report.codesByTag["highway=path"]?["L30"], 7)
    }

    func testARaisedStopThrowsRatherThanLeavingAPartLedger() {
        let stop = StopFlag()
        stop.raise()
        var report = RecoveryReport()
        XCTAssertThrowsError(try TagLedger.tally(evidence(witnesses: 10000), into: &report, stop: stop)) {
            XCTAssertTrue($0 is CancellationError)
        }
        XCTAssertTrue(report.codesByTag.isEmpty)
    }

    private func evidence(witnesses: Int) -> Evidence {
        var code = CodeEvidence(kind: .line, type: 0x30)
        for id in 1...witnesses { code.sources[Int64(id)] = ["highway": "path"] }
        return Evidence(codes: ["L30": code])
    }
}
