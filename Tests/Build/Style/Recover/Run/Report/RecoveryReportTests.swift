import XCTest

@testable import kmap

final class RecoveryReportTests: XCTestCase {
    func testSettledCodesAreThoseLeftBeforeWithAMeaningNow() {
        var report = RecoveryReport()
        let statuses: [CodeStatus] = [.resolved, .noRule, .mixed, .singleWitness, .noEvidence, .resolved]
        for (at, status) in statuses.enumerated() {
            report.outcomes["L\(at)"] = CodeOutcome(
                kind: .line,
                type: at,
                witnesses: 1,
                elements: 1,
                unmatched: 0,
                ambiguous: 0,
                meaning: "",
                status: status
            )
        }
        var before = RecoveryRemainder()
        for type in 0..<5 { before.seen[Evidence.slot(.line, type)] = RemainderSighting() }
        XCTAssertEqual(report.settled(of: before), 2)
        XCTAssertEqual(report.settled(of: RecoveryRemainder()), 0)
    }
}
