import XCTest

@testable import kmap

final class CPUTicksTests: XCTestCase {
    /// Counters that did not move or went back.
    func testAPairOfReadingsThatSaysNothingAnswersNothing() {
        let now = CPUTicks(busy: 500, total: 1_000)
        XCTAssertNil(now.busyShare(since: now), "no time passed")
        XCTAssertNil(
            CPUTicks(busy: 400, total: 900).busyShare(since: now),
            "counters that went backwards"
        )
        XCTAssertNil(
            CPUTicks(busy: 400, total: 1_100).busyShare(since: now),
            "busy went backwards while total did not"
        )
    }

    func testTheRateIsBusyOverElapsed() {
        let was = CPUTicks(busy: 1_000, total: 4_000)
        XCTAssertEqual(
            CPUTicks(busy: 1_050, total: 4_100).busyShare(since: was),
            0.5
        )
        XCTAssertEqual(
            CPUTicks(busy: 1_000, total: 4_100).busyShare(since: was),
            0.0,
            "idle is a real answer, unlike no answer at all"
        )
        XCTAssertEqual(
            CPUTicks(busy: 1_500, total: 4_100).busyShare(since: was),
            1.0
        )
    }
}
