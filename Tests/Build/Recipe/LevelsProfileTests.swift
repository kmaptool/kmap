import XCTest

@testable import kmap

final class LevelsProfileTests: XCTestCase {
    func testTheOverviewOwnsEveryBandFromSixteenBitsUp() {
        // A coarse level on the tiles would cost a re-render per map.
        XCTAssertEqual(LevelsProfile.smooth.overviewLevels, "7:16, 8:15, 9:14, 10:13")
        XCTAssertFalse(
            LevelsProfile.smooth.levels.contains("16"),
            "bits 16 is back on the tiles, which is the stall we removed"
        )
    }

    func testTheCombinedLadderKeepsStrictlyDecreasingBits() {
        let both = LevelsProfile.smooth.levels + ", " + LevelsProfile.smooth.overviewLevels
        let rungs = both.split(separator: ",").map { rung -> (Int, Int) in
            let pair = rung.split(separator: ":").map { Int($0.trimmingCharacters(in: .whitespaces))! }
            return (pair[0], pair[1])
        }
        XCTAssertEqual(rungs.map(\.0), Array(0...(rungs.count - 1)), "level numbers must run 0,1,2,...")
        for (a, b) in zip(rungs, rungs.dropFirst()) {
            XCTAssertGreaterThan(a.1, b.1, "level \(b.0) is not coarser than level \(a.0)")
        }
        XCTAssertLessThanOrEqual(LevelsProfile.smooth.levelCount, 8, "mkgmap allows at most 8 tile levels")
    }
}
