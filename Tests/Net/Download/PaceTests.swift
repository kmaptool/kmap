import XCTest

@testable import kmap

final class PaceTests: XCTestCase {
    private let start = Date(timeIntervalSince1970: 1_700_000_000)
    private func at(_ seconds: TimeInterval) -> Date { start.addingTimeInterval(seconds) }

    func testItSaysNothingBeforeTheSampleCoversAnyTime() {
        var pace = Pace()
        pace.note(done: 0, at: at(0))
        pace.note(done: 6, at: at(1.5))
        XCTAssertNil(pace.rate(at: at(1.5)))
        XCTAssertNil(pace.secondsLeft(1_400, at: at(1.5)))
    }

    func testItSaysNothingUntilEnoughPartsHaveFinished() {
        var pace = Pace()
        pace.note(done: 0, at: at(0))
        pace.note(done: 2, at: at(30))
        XCTAssertNil(pace.secondsLeft(1_000, at: at(30)))
    }

    func testOnceTheWindowHoldsARealSampleItAnswers() {
        var pace = Pace()
        for second in stride(from: 0, through: 40, by: 2) {
            pace.note(done: second / 2, at: at(TimeInterval(second)))
        }
        // 1 part in 2 s.
        let left = try? XCTUnwrap(pace.secondsLeft(900, at: at(40)))
        XCTAssertEqual(left ?? 0, 1_800, accuracy: 60)
    }

    func testABurstDoesNotConvinceItTheJobIsNearlyDone() {
        var pace = Pace()
        var done = 0
        var now: TimeInterval = 0
        for _ in 0..<12 {
            // None for 12 s, then 6 at once.
            for tick in stride(from: 0.0, to: 12.0, by: 0.3) {
                pace.note(done: done, at: at(now + tick))
            }
            now += 12
            done += 6
            pace.note(done: done, at: at(now))
        }
        let left = try? XCTUnwrap(pace.secondsLeft(1_400, at: at(now)))
        XCTAssertGreaterThan(left ?? 0, 1_500, "the rate is not that of a batch")
        XCTAssertEqual(
            left ?? 0,
            2_800,
            accuracy: 700,
            "1 batch more or less is in the window"
        )
    }

    func testItFollowsALinkThatSpeedsUp() {
        var pace = Pace()
        var done = 0
        for second in stride(from: 0, through: 60, by: 3) {  // 1 in 3 s
            pace.note(done: done, at: at(TimeInterval(second)))
            done += 1
        }
        let slow = pace.secondsLeft(600, at: at(60)) ?? 0
        for tenth in stride(from: 60.5, through: 130, by: 0.5) {  // 2 per second
            done += 1
            pace.note(done: done, at: at(tenth))
        }
        let fast = pace.secondsLeft(600, at: at(130)) ?? 0
        XCTAssertLessThan(fast, slow / 3, "\(fast) against \(slow)")
    }

    func testTheLastPartClaimsNoTimeAtAll() {
        var pace = Pace()
        for second in stride(from: 0, through: 40, by: 1) {
            pace.note(done: second, at: at(TimeInterval(second)))
        }
        XCTAssertNil(pace.secondsLeft(0, at: at(40)))
    }

    func testAStalledJobSaysNothingRatherThanForever() {
        // At a rate of 0 the time would be infinite.
        var pace = Pace()
        for second in stride(from: 0, through: 90, by: 1) {
            pace.note(done: 40, at: at(TimeInterval(second)))
        }
        XCTAssertNil(pace.secondsLeft(500, at: at(90)))
    }

    func testTheWindowKeepsTheSampleFromGrowingWithoutEnd() {
        // An hour at 5 samples per second.
        var pace = Pace()
        for tick in stride(from: 0.0, through: 3_600.0, by: 0.2) {
            pace.note(done: Int(tick / 2), at: at(tick))
        }
        let left = try? XCTUnwrap(pace.secondsLeft(1_000, at: at(3_600)))
        XCTAssertEqual(left ?? 0, 2_000, accuracy: 100)
    }
}
