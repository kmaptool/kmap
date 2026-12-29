import XCTest

@testable import kmap

/// The rule by itself. `BurnPeaksTests` has it on tiles.
final class SummitAgreementTests: XCTestCase {
    /// - Returns: whether it holds, and which grounds it asked for.
    private func holds(
        _ ele: Double,
        highest: Int,
        node: Int?,
        around: ClosedRange<Int>?,
        threshold: Double? = nil
    ) -> (Bool, asked: String) {
        var asked = ""
        let agreement = SummitAgreement(threshold: threshold, radius: 100)
        let holds = agreement.holds(
            ele,
            highest: highest,
            node: {
                asked += "node "
                return node
            },
            around: {
                asked += "\(Int($0)) m"
                return around
            }
        )
        return (holds, asked)
    }

    func testTheGroundFurtherAwayIsReadOnlyWhereItDecides() {
        for (ele, highest, node, around, isRaised, asked) in [
            (939.0, 1000, 990, 500...1000, false, ""), (1050, 1000, 990, 500...1000, true, "node "),
            (1100, 1000, 1000, 700...1000, true, "node 300 m"), (1200, 1000, 1000, 700...1000, false, "node 300 m"),
            (1100, 1000, 1000, 700...1060, false, "node 300 m"), (1100, 1000, 1000, 700...1040, true, "node 300 m")
        ] as [(Double, Int, Int, ClosedRange<Int>, Bool, String)] {
            let found = holds(ele, highest: highest, node: node, around: around)
            XCTAssertEqual(found.0, isRaised, "\(ele)")
            XCTAssertEqual(found.asked, asked, "\(ele)")
        }
        XCTAssertFalse(holds(1100, highest: 1000, node: nil, around: 700...1000).0)
        XCTAssertFalse(holds(1100, highest: 1000, node: 1000, around: nil).0)
    }

    func testALimitAskedForIsTheOnlyOne() {
        for (ele, isRaised) in [(1100.0, true), (900, true), (1101, false), (899, false)] {
            let found = holds(ele, highest: 1000, node: nil, around: nil, threshold: 100)
            XCTAssertEqual(found.0, isRaised, "\(ele)")
            XCTAssertEqual(found.asked, "")
        }
    }
}
