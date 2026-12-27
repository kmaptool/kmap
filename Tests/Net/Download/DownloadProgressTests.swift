import XCTest

@testable import kmap

/// Several connections count into 1 progress, which the render loop reads meanwhile.
final class DownloadProgressTests: XCTestCase {
    func testNothingIsKnownBeforeTheSizeIs() {
        // The screen reads these before the first answer.
        let progress = DownloadProgress()
        XCTAssertEqual(progress.total, 0)
        XCTAssertEqual(progress.received, 0)
        XCTAssertEqual(progress.fraction, 0)
        XCTAssertEqual(progress.rate, 0)
        XCTAssertEqual(progress.eta, .infinity)
        XCTAssertFalse(progress.stage.isEmpty)
    }

    func testEachConnectionCountsIntoTheWhole() {
        let progress = DownloadProgress()
        progress.begin(total: 1000, partTotals: [400, 600], alreadyOnDisk: 0)
        progress.advance(part: 0, by: 200)
        progress.advance(part: 1, by: 300)
        XCTAssertEqual(progress.received, 500)
        XCTAssertEqual(progress.fraction, 0.5)
    }

    func testTheBytesOfAPartAreNotOfTheOthers() {
        let progress = DownloadProgress()
        progress.begin(total: 300, partTotals: [100, 200], alreadyOnDisk: 30)
        progress.seedPart(0, bytes: 30)
        XCTAssertEqual([0, 1].map(progress.received(besides:)), [0, 30])
        progress.advance(part: 0, by: 20)
        XCTAssertEqual([0, 1].map(progress.received(besides:)), [0, 50])
        progress.restartPart(0)
        XCTAssertEqual([0, 1].map(progress.received(besides:)), [0, 0])
    }

    func testAPartOutsideTheRangeIsIgnoredRatherThanCrashing() {
        // A cancelled download may still deliver.
        let progress = DownloadProgress()
        progress.begin(total: 100, partTotals: [100], alreadyOnDisk: 0)
        progress.advance(part: 7, by: 50)
        progress.seedPart(7, bytes: 50)
        XCTAssertEqual(progress.received, 0)
    }

    func testWhatIsAlreadyOnDiskCountsAsReceivedButNotAsSpeed() {
        // Else a resumed download would start with an impossible rate.
        let progress = DownloadProgress()
        progress.begin(total: 1000, partTotals: [1000], alreadyOnDisk: 900)
        XCTAssertEqual(progress.received, 900)
        XCTAssertEqual(progress.fraction, 0.9)
        XCTAssertEqual(progress.rate, 0)
    }

    func testTheRateIsNotGuessedAtFromTheFirstInstant() {
        // The rate needs half a second of samples.
        let progress = DownloadProgress()
        progress.begin(total: 1_000_000, partTotals: [1_000_000], alreadyOnDisk: 0)
        progress.advance(part: 0, by: 100_000)
        XCTAssertEqual(progress.rate, 0)
        XCTAssertEqual(progress.eta, .infinity)
    }

    func testTheCountersHoldUpUnderEveryConnectionAtOnce() {
        let progress = DownloadProgress()
        let parts = 8
        progress.begin(
            total: Int64(parts * 1000),
            partTotals: Array(repeating: 1000, count: parts),
            alreadyOnDisk: 0
        )
        DispatchQueue.concurrentPerform(iterations: parts) { part in
            for _ in 0..<1000 { progress.advance(part: part, by: 1) }
        }
        XCTAssertEqual(progress.received, Int64(parts * 1000))
        XCTAssertEqual(progress.fraction, 1)
    }

    func testStartingAgainForgetsTheLastDownload() {
        let progress = DownloadProgress()
        progress.begin(total: 100, partTotals: [100], alreadyOnDisk: 0)
        progress.advance(part: 0, by: 100)
        progress.begin(total: 500, partTotals: [200, 300], alreadyOnDisk: 0)
        XCTAssertEqual(progress.received, 0)
        XCTAssertEqual(progress.total, 500)
    }

    // MARK: The line a stage shows

    func testTheLineCarriesBytesRateAndTheTimeItIsGiven() {
        let progress = DownloadProgress()
        progress.begin(total: 2_000_000, partTotals: [2_000_000], alreadyOnDisk: 0)
        progress.advance(part: 0, by: 500_000)
        let line = progress.line(secondsLeft: 75)
        XCTAssertTrue(line.hasPrefix("\(Fmt.bytes(500_000)) / \(Fmt.bytes(2_000_000))"), line)
        XCTAssertTrue(line.contains(Fmt.duration(75)), line)
        XCTAssertEqual(line.components(separatedBy: DownloadProgress.separator).count, 3)
    }

    func testNoTimeIsShownUntilThereIsOne() {
        let progress = DownloadProgress()
        progress.begin(total: 100, partTotals: [100], alreadyOnDisk: 0)
        for left in [nil, Double.infinity] as [Double?] {
            XCTAssertEqual(
                progress.line(secondsLeft: left)
                    .components(separatedBy: DownloadProgress.separator).count,
                2
            )
        }
    }
}
