import XCTest

@testable import kmap

final class AreaVotesTests: XCTestCase {
    func testLaterAreasCountWhereTheUntouchedAreFewOrLackThePoint() {
        for (before, later, basis, told) in [
            ((22, 3), (951, 727), AreaBasis.all, (973, 730)), ((22, 11), (951, 727), .before, (22, 11)),
            ((22, 10), (2, 2), .all, (24, 12)), ((22, 9), (2, 2), .before, (22, 9)), ((3, 2), (0, 0), .before, (3, 2)),
            // Malls of 5 years ago, most of them rebuilt or renamed since.
            ((2, 1), (287, 105), .points, (107, 106)), ((2, 1), (287, 57), .points, (59, 58)),
            ((2, 1), (287, 56), .before, (2, 1)), ((0, 0), (3, 3), .points, (3, 3)), ((0, 0), (3, 2), .before, (0, 0)),
            ((2, 1), (8, 1), .points, (3, 2)), ((2, 0), (4, 1), .before, (2, 0)), ((2, 0), (3, 1), .before, (2, 0)),
            ((2, 0), (4, 2), .points, (4, 2))
        ] {
            let votes = AreaVotes(
                before: AreaCount(areas: before.0, pointed: before.1),
                later: AreaCount(areas: later.0, pointed: later.1)
            )
            XCTAssertEqual(votes.basis, basis, "\(before) \(later)")
            XCTAssertEqual(votes.told, AreaCount(areas: told.0, pointed: told.1), "\(before) \(later)")
        }
    }
}
