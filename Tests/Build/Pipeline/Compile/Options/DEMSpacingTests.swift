import XCTest

@testable import kmap

final class DEMSpacingTests: XCTestCase {
    func testTheDEMLadderIsTheMeasuredConstant() {
        // Checked on devices.
        let one = DEMSpacing.list(for: .smooth, oneArcSecond: true)
        XCTAssertEqual(one, "3312,5568,9360,15760,26496,52992,106048")
        let three = DEMSpacing.list(for: .smooth, oneArcSecond: false)
        XCTAssertEqual(three, "9936,12704,16224,20736,26496,52992,106048")
    }

    func testEveryProfileKeepsTheMeasuredCoarseEnd() {
        for profile in LevelsProfile.all {
            for oneArcSecond in [true, false] {
                let name = "\(profile.id), \(oneArcSecond ? 1 : 3) arc seconds"
                let dists = DEMSpacing.list(for: profile, oneArcSecond: oneArcSecond)
                    .split(separator: ",").compactMap { Int($0) }
                XCTAssertEqual(dists, dists.sorted(), "\(name): mkgmap needs them increasing")
                XCTAssertEqual(Set(dists).count, dists.count, "\(name): a repeated rung is a wasted level")
                XCTAssertLessThanOrEqual(dists.count, profile.levelCount, "\(name): more rungs than levels")
                XCTAssertTrue(dists.allSatisfy { $0 % 16 == 0 }, "\(name): mkgmap rounds to 16s")
                XCTAssertEqual(
                    Array(dists.suffix(3)),
                    [26496, 52992, 106048],
                    "\(name): the measured coarse end must survive whole"
                )
            }
        }
    }
}
