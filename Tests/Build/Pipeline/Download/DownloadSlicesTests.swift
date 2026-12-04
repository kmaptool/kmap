import XCTest

@testable import kmap

final class DownloadSlicesTests: XCTestCase {
    func testEachRegionOwnsItsSliceOfTheBar() {
        XCTAssertEqual(BuildPipeline.DownloadSlices.equal(3).fraction(region: 0, at: 0), 0)
        XCTAssertEqual(BuildPipeline.DownloadSlices.equal(3).fraction(region: 0, at: 1), 1.0 / 3, accuracy: 1e-9)
        XCTAssertEqual(BuildPipeline.DownloadSlices.equal(3).fraction(region: 1, at: 0.5), 0.5, accuracy: 1e-9)
        XCTAssertEqual(BuildPipeline.DownloadSlices.equal(3).fraction(region: 2, at: 1), 1, accuracy: 1e-9)
    }

    func testALaterRegionCanNeverSitBehindAnEarlierOne() {
        // `advance()` takes the greater.
        var last = -1.0
        for region in 0..<3 {
            for step in stride(from: 0.0, through: 1.0, by: 0.25) {
                let f = BuildPipeline.DownloadSlices.equal(3).fraction(region: region, at: step)
                XCTAssertGreaterThanOrEqual(f, last)
                last = f
            }
        }
        XCTAssertEqual(last, 1)
    }

    func testASingleRegionKeepsThePlainBar() {
        XCTAssertEqual(BuildPipeline.DownloadSlices.equal(1).fraction(region: 0, at: 0.62), 0.62, accuracy: 1e-9)
    }

    func testAWildFractionIsClampedIntoItsSlice() {
        XCTAssertEqual(BuildPipeline.DownloadSlices.equal(2).fraction(region: 0, at: 1.2), 0.5, accuracy: 1e-9)
        XCTAssertEqual(BuildPipeline.DownloadSlices.equal(2).fraction(region: 1, at: -0.1), 0.5, accuracy: 1e-9)
    }

    func testANewPieceOfWorkStartsTheBarAgain() {
        var stage = BuildPipeline.Stage(id: .download)
        stage.status = .running
        stage.advance(to: 1)  // the cached copy was verified
        XCTAssertEqual(stage.fraction, 1)

        stage.fraction = nil  // what beginPhase does
        stage.advance(to: 0.01)  // the fresh download starts
        XCTAssertEqual(
            stage.fraction ?? 1,
            0.01,
            accuracy: 0.001,
            "a new piece of work counts from its own beginning"
        )
    }

    func testWithinOnePieceOfWorkItStillOnlyAdvances() {
        var stage = BuildPipeline.Stage(id: .download)
        stage.status = .running
        stage.advance(to: 0.5)
        stage.advance(to: 0.2)
        XCTAssertEqual(stage.fraction ?? 0, 0.5, accuracy: 0.001)
    }

    private func pipeline() -> BuildPipeline {
        let settings = SettingsStore()
        let toolchain = Toolchain(settings: settings)
        let region = Region(
            id: "continent/small-region",
            name: "Small Region",
            parentID: nil,
            pbfURL: nil,
            bbox: .empty,
            boxes: []
        )
        let style = MapStyle(
            id: "plain",
            name: "Plain",
            summary: "",
            origin: .builtin,
            styleDirectory: nil,
            typURL: nil,
            familyID: 6300,
            productID: 1
        )
        let recipe = BuildRecipe(
            region: region,
            style: style,
            outputDirectory: URL(fileURLWithPath: NSTemporaryDirectory())
        )
        return BuildPipeline(
            recipe: recipe,
            settings: settings,
            toolchain: toolchain
        )
    }

    private func downloadBar(_ build: BuildPipeline) -> Double? {
        build.snapshot().stages.first { $0.id == .download }?.fraction
    }

    /// The region is announced and reports phases without a fraction in between.
    func testTheBarDoesNotStartOverForTheNextRegion() {
        let build = pipeline()
        build.set(.download, .running, "starting")
        build.detail(.download, "1/3", fraction: BuildPipeline.DownloadSlices.equal(3).fraction(region: 0, at: 1))
        build.detail(.download, "1/3 verifying checksum")

        build.set(.download, .running, "starting")
        build.detail(.download, "verifying cached copy")
        XCTAssertEqual(
            downloadBar(build) ?? 0,
            1.0 / 3,
            accuracy: 1e-9,
            "the second region begins where the first ended"
        )

        build.detail(.download, "2/3", fraction: BuildPipeline.DownloadSlices.equal(3).fraction(region: 1, at: 0.5))
        XCTAssertEqual(downloadBar(build) ?? 0, 0.5, accuracy: 1e-9)
    }

    /// The bar of the build would then stand still.
    func testOneRegionOfThreeIsNotTheWholeDownload() {
        let build = pipeline()
        build.set(.download, .running, "starting")
        build.detail(.download, "1/3", fraction: BuildPipeline.DownloadSlices.equal(3).fraction(region: 0, at: 1))
        let afterOne = build.snapshot().overall
        build.detail(.download, "3/3", fraction: BuildPipeline.DownloadSlices.equal(3).fraction(region: 2, at: 1))
        XCTAssertGreaterThan(build.snapshot().overall, afterOne)
    }

    func testALargerRegionOwnsMoreOfTheBar() {
        // 40, 130 and 310 MB.
        let slices = BuildPipeline.DownloadSlices(sizes: [40, 130, 310])
        XCTAssertEqual(slices.fraction(region: 0, at: 1), 40.0 / 480, accuracy: 1e-9)
        XCTAssertEqual(slices.fraction(region: 1, at: 0), 40.0 / 480, accuracy: 1e-9)
        XCTAssertEqual(slices.fraction(region: 1, at: 1), 170.0 / 480, accuracy: 1e-9)
        XCTAssertEqual(slices.fraction(region: 2, at: 0.5), (170.0 + 155) / 480, accuracy: 1e-9)
        XCTAssertEqual(slices.fraction(region: 2, at: 1), 1, accuracy: 1e-9)
    }

    func testTheBarMovesAtThePaceOfTheBytes() {
        let slices = BuildPipeline.DownloadSlices(sizes: [100, 300])
        XCTAssertEqual(slices.fraction(region: 1, at: 1.0 / 3), 0.5, accuracy: 1e-9)
    }

    func testOneUnknownSizeMakesTheSlicesEqual() {
        // No proportion is known.
        let slices = BuildPipeline.DownloadSlices(sizes: [40, 0, 310])
        XCTAssertEqual(slices.fraction(region: 0, at: 1), 1.0 / 3, accuracy: 1e-9)
        XCTAssertEqual(slices.fraction(region: 2, at: 0), 2.0 / 3, accuracy: 1e-9)
    }

    func testWeightedSlicesNeverMoveBackwards() {
        let slices = BuildPipeline.DownloadSlices(sizes: [7, 1, 900, 3])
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
        let slices = BuildPipeline.DownloadSlices(sizes: [100, 500, 300], served: [1])
        XCTAssertEqual(slices.fraction(region: 0, at: 1), 0.25, accuracy: 1e-9)
        XCTAssertEqual(slices.fraction(region: 1, at: 1), 0.25, accuracy: 1e-9)
        XCTAssertEqual(slices.fraction(region: 2, at: 0), 0.25, accuracy: 1e-9)
        XCTAssertEqual(slices.fraction(region: 2, at: 1), 1, accuracy: 1e-9)
    }

    func testAnUnknownSizeTheCacheServesLeavesTheOthersByTheirBytes() {
        let slices = BuildPipeline.DownloadSlices(sizes: [0, 100, 300], served: [0])
        XCTAssertEqual(slices.fraction(region: 1, at: 1), 0.25, accuracy: 1e-9)
    }

    func testARegionOutsideThePlanIsNotACrash() {
        XCTAssertEqual(BuildPipeline.DownloadSlices(sizes: [1, 2]).fraction(region: 5, at: 1), 0)
    }

    func testTheTimeLeftCoversTheRegionsStillToCome() {
        // 43.7 MB of this file and 313.6 MB after it, at 2.6 MB/s.
        let left = BuildPipeline.stageSecondsLeft(
            fileSecondsLeft: 43.7 / 2.6,
            rate: 2.6e6,
            bytesAfterThisFile: 313_600_000
        )
        XCTAssertEqual(left ?? 0, (43.7 + 313.6) / 2.6, accuracy: 0.01)
    }

    func testTheLastRegionsTimeLeftIsItsOwn() {
        XCTAssertEqual(
            BuildPipeline.stageSecondsLeft(
                fileSecondsLeft: 65,
                rate: 4e6,
                bytesAfterThisFile: 0
            ) ?? 0,
            65,
            accuracy: 1e-9
        )
    }

    func testNothingIsSaidBeforeTheRateSettles() {
        XCTAssertNil(
            BuildPipeline.stageSecondsLeft(
                fileSecondsLeft: .infinity,
                rate: 0,
                bytesAfterThisFile: 100
            )
        )
        XCTAssertNil(
            BuildPipeline.stageSecondsLeft(
                fileSecondsLeft: 10,
                rate: 0,
                bytesAfterThisFile: 100
            )
        )
    }
}
