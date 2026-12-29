import XCTest

@testable import kmap

final class ZoomRungsTests: XCTestCase {
    /// In the zoom grid a bare rung number would read as a distance.
    func testEveryRungOfEveryLadderHasARoughScaleThatFitsItsColumn() {
        for profile in LevelsProfile.all {
            for bits in ZoomRungs(levels: profile.levels).bits {
                let short = ZoomRungs.shortScale(bits: bits)
                XCTAssertNotNil(short, "\(profile.id) rung \(bits)")
                XCTAssertTrue(short?.hasPrefix("≈") ?? false, "\(profile.id) rung \(bits) reads as exact")
                XCTAssertLessThanOrEqual(short?.count ?? 0, 6, "\(profile.id) rung \(bits)")
            }
        }
    }
}
