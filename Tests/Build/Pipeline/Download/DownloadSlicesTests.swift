import XCTest

@testable import kmap

final class DownloadSlicesTests: XCTestCase {
    func testEachRegionOwnsItsSliceOfTheBar() {
        XCTAssertEqual(equal(3).fraction(region: 0, at: 0), 0)
        XCTAssertEqual(equal(3).fraction(region: 0, at: 1), 1.0 / 3, accuracy: 1e-9)
        XCTAssertEqual(equal(3).fraction(region: 1, at: 0.5), 0.5, accuracy: 1e-9)
        XCTAssertEqual(equal(3).fraction(region: 2, at: 1), 1, accuracy: 1e-9)
    }

    func testALaterRegionCanNeverSitBehindAnEarlierOne() {
        // `advance()` takes the greater.
        var last = -1.0
        for region in 0..<3 {
            for step in stride(from: 0.0, through: 1.0, by: 0.25) {
                let f = equal(3).fraction(region: region, at: step)
                XCTAssertGreaterThanOrEqual(f, last)
                last = f
            }
        }
        XCTAssertEqual(last, 1)
    }

    func testASingleRegionKeepsThePlainBar() {
        XCTAssertEqual(equal(1).fraction(region: 0, at: 0.62), 0.62, accuracy: 1e-9)
    }

    func testAWildFractionIsClampedIntoItsSlice() {
        XCTAssertEqual(equal(2).fraction(region: 0, at: 1.2), 0.5, accuracy: 1e-9)
        XCTAssertEqual(equal(2).fraction(region: 1, at: -0.1), 0.5, accuracy: 1e-9)
    }

    /// The region is announced and reports phases without a fraction in between.
    func testTheBarDoesNotStartOverForTheNextRegion() {
        let board = StageBoard()
        board.set(.download, .running, "starting")
        board.detail(.download, "1/3", fraction: equal(3).fraction(region: 0, at: 1))
        board.detail(.download, "1/3 verifying checksum")

        board.set(.download, .running, "starting")
        board.detail(.download, "verifying cached copy")
        XCTAssertEqual(
            downloadBar(board) ?? 0,
            1.0 / 3,
            accuracy: 1e-9,
            "the second region begins where the first ended"
        )

        board.detail(.download, "2/3", fraction: equal(3).fraction(region: 1, at: 0.5))
        XCTAssertEqual(downloadBar(board) ?? 0, 0.5, accuracy: 1e-9)
    }

    /// Or the build's bar stands still.
    func testOneRegionOfThreeIsNotTheWholeDownload() {
        let board = StageBoard(), slices = equal(3)
        func overall() -> Double {
            BuildSnapshot(stages: board.stages, finished: false, cancelled: false, outputs: [], startedAt: Date())
                .overall
        }
        board.set(.download, .running, "starting")
        board.detail(.download, "1/3", fraction: slices.fraction(region: 0, at: 1))
        let afterOne = overall()
        board.detail(.download, "3/3", fraction: slices.fraction(region: 2, at: 1))
        XCTAssertGreaterThan(overall(), afterOne)
    }

    func testALargerRegionOwnsMoreOfTheBar() {
        let slices = DownloadSlices(sizes: [40, 130, 310])
        XCTAssertEqual(slices.fraction(region: 0, at: 1), 40.0 / 480, accuracy: 1e-9)
        XCTAssertEqual(slices.fraction(region: 1, at: 0), 40.0 / 480, accuracy: 1e-9)
        XCTAssertEqual(slices.fraction(region: 1, at: 1), 170.0 / 480, accuracy: 1e-9)
        XCTAssertEqual(slices.fraction(region: 2, at: 0.5), (170.0 + 155) / 480, accuracy: 1e-9)
        XCTAssertEqual(slices.fraction(region: 2, at: 1), 1, accuracy: 1e-9)
    }

    func testTheBarMovesAtThePaceOfTheBytes() {
        let slices = DownloadSlices(sizes: [100, 300])
        XCTAssertEqual(slices.fraction(region: 1, at: 1.0 / 3), 0.5, accuracy: 1e-9)
    }

    func testOneUnknownSizeMakesTheSlicesEqual() {
        // No proportion is known.
        let slices = DownloadSlices(sizes: [40, 0, 310])
        XCTAssertEqual(slices.fraction(region: 0, at: 1), 1.0 / 3, accuracy: 1e-9)
        XCTAssertEqual(slices.fraction(region: 2, at: 0), 2.0 / 3, accuracy: 1e-9)
    }

    func testWeightedSlicesNeverMoveBackwards() {
        let slices = DownloadSlices(sizes: [7, 1, 900, 3])
        var last = 0.0
        for region in 0..<4 {
            for step in stride(from: 0.0, through: 1.0, by: 0.1) {
                let f = slices.fraction(region: region, at: step)
                XCTAssertGreaterThanOrEqual(f, last - 1e-12)
                last = f
            }
        }
        XCTAssertEqual(last, 1, accuracy: 1e-9)
    }

    func testARegionTheCacheServesTakesNoSlice() {
        let slices = DownloadSlices(sizes: [100, 500, 300], served: [1])
        XCTAssertEqual(slices.fraction(region: 0, at: 1), 0.25, accuracy: 1e-9)
        XCTAssertEqual(slices.fraction(region: 1, at: 1), 0.25, accuracy: 1e-9)
        XCTAssertEqual(slices.fraction(region: 2, at: 0), 0.25, accuracy: 1e-9)
        XCTAssertEqual(slices.fraction(region: 2, at: 1), 1, accuracy: 1e-9)
    }

    func testAnUnknownSizeTheCacheServesLeavesTheOthersByTheirBytes() {
        let slices = DownloadSlices(sizes: [0, 100, 300], served: [0])
        XCTAssertEqual(slices.fraction(region: 1, at: 1), 0.25, accuracy: 1e-9)
    }

    func testSizesOfAMadServerAreNotACrash() {
        let slices = DownloadSlices(sizes: [.max, .max])
        XCTAssertEqual(slices.fraction(region: 0, at: 1), 0.5, accuracy: 1e-9)
    }

    func testARegionOutsideThePlanIsNotACrash() {
        XCTAssertEqual(DownloadSlices(sizes: [1, 2]).fraction(region: 5, at: 1), 0)
    }

    func testTheTimeLeftCoversTheRegionsStillToCome() {
        // 43.7 MB of this file and 313.6 MB after it, at 2.6 MB/s.
        let left = DownloadSlices.secondsLeft(
            ofFile: 43.7 / 2.6,
            rate: 2.6e6,
            bytesAfter: 313_600_000
        )
        XCTAssertEqual(left ?? 0, (43.7 + 313.6) / 2.6, accuracy: 0.01)
    }

    func testTheLastRegionsTimeLeftIsItsOwn() {
        XCTAssertEqual(
            DownloadSlices.secondsLeft(
                ofFile: 65,
                rate: 4e6,
                bytesAfter: 0
            ) ?? 0,
            65,
            accuracy: 1e-9
        )
    }

    func testNothingIsSaidBeforeTheRateSettles() {
        XCTAssertNil(
            DownloadSlices.secondsLeft(
                ofFile: .infinity,
                rate: 0,
                bytesAfter: 100
            )
        )
        XCTAssertNil(
            DownloadSlices.secondsLeft(
                ofFile: 10,
                rate: 0,
                bytesAfter: 100
            )
        )
    }

    private func equal(_ count: Int) -> DownloadSlices { DownloadSlices(sizes: Array(repeating: 0, count: count)) }

    private func downloadBar(_ board: StageBoard) -> Double? {
        board.stages.first { $0.id == .download }?.fraction
    }
}
