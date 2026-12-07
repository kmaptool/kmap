import XCTest

@testable import kmap

final class FetchLineTests: XCTestCase {
    func testItAlwaysSaysHowManyTilesAndHowMuchHasComeDown() {
        XCTAssertEqual(line(done: 20, of: 125, received: 0, elapsed: 0), "Copernicus 20/125 · 0 B")
        XCTAssertTrue(
            line(done: 20, of: 125, received: 240_000_000)
                .hasPrefix("Copernicus 20/125 · 240.0 MB")
        )
    }

    func testNothingIsSaidAboutSpeedForTheFirstSecond() {
        let early = line(done: 1, received: 5_000_000, elapsed: 0.4, secondsLeft: 90)
        XCTAssertFalse(early.contains("/s"), early)
        XCTAssertFalse(early.contains("left"), early)
    }

    func testTheRateIsWhatHasActuallyComeDownOverTheTimeItTook() {
        let text = line(done: 10, received: 100_000_000, elapsed: 10)
        XCTAssertTrue(text.contains("10.0 MB/s"), text)
    }

    func testTheTimeLeftIsWhateverThePaceWorkedOut() {
        XCTAssertTrue(
            line(
                done: 10,
                of: 100,
                received: 100_000_000,
                elapsed: 10,
                secondsLeft: 90
            ).contains("1m 30s left")
        )
    }

    func testNothingIsSaidAboutTimeWhileThePaceIsStillWatching() {
        let text = line(done: 3, received: 30_000_000, elapsed: 5, secondsLeft: nil)
        XCTAssertTrue(text.contains("MB/s"), text)
        XCTAssertFalse(text.contains("left"), text)
    }

    func testAnEmptyFetchDoesNotDivideByZero() {
        XCTAssertFalse(line(done: 0, of: 0, received: 0, elapsed: 30).isEmpty)
        XCTAssertFalse(line(done: 0, of: 0, received: 1_000, elapsed: 30).isEmpty)
    }

    private func line(
        done: Int = 0,
        of total: Int = 100,
        received: Int64 = 0,
        elapsed: TimeInterval = 10,
        secondsLeft: Double? = nil
    ) -> String {
        FetchLine.text(
            source: "Copernicus",
            done: done,
            of: total,
            received: received,
            elapsed: elapsed,
            secondsLeft: secondsLeft
        )
    }
}
