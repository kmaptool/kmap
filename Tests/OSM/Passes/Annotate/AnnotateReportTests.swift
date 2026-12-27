import XCTest

@testable import kmap

final class AnnotateReportTests: XCTestCase {
    private func lines(_ change: (inout RepairPlan) -> Void) -> [String] {
        var scanned = AnnotateScanResults()
        change(&scanned.repair.plan)
        return AnnotateReport(scanned: scanned, radius: 5).repairLines
    }

    func testOnlyTheRepairsThatWereMadeAreTold() {
        let ends = "joined 0 disconnected road end(s); road ends within 5.0 m of another road: 0"
        XCTAssertEqual(lines { _ in }, [ends])
        let made = lines {
            $0.united = 1
            $0.attached = 1
            $0.crossed = 1
        }
        XCTAssertEqual(
            made,
            [
                ends, "merged the nodes of 1 crossing(s) mapped with a separate node on each road",
                "joined 1 node(s) on the line of another road to that road",
                "joined 1 crossing(s) mapped without a common node"
            ]
        )
    }
}
