import XCTest

@testable import kmap

final class RegionIndexCacheTests: XCTestCase {
    func testTheKeptIndexIsFreshForAWeek() throws {
        let file = try scratchFolder().appendingPathComponent("index"), now = Date()
        XCTAssertFalse(RegionIndexCache.isFresh(file, now: now))
        try FileTools.write("x", to: file)
        for (age, isFresh) in [(1.0, true), (6 * .day, true), (8 * .day, false), (-.day, false)] {
            try FileDates.setModified(file, to: now.addingTimeInterval(-age))
            XCTAssertEqual(RegionIndexCache.isFresh(file, now: now), isFresh, "\(age)")
        }
    }
}
