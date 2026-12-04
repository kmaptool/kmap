import XCTest

@testable import kmap

final class OverallProgressTests: XCTestCase {
    func testOverallNeverMovesBackwards() {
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
        let pipeline = BuildPipeline(
            recipe: recipe,
            settings: settings,
            toolchain: toolchain
        )
        pipeline.set(.preflight, .done)
        pipeline.set(.download, .done)
        pipeline.set(.elevation, .skipped)
        pipeline.set(.elevationBuild, .skipped)
        pipeline.set(.split, .running, "cutting")
        pipeline.detail(.split, "cutting", fraction: 0.8)
        let cut = pipeline.snapshot().overall
        pipeline.set(.split, .done)
        pipeline.set(.split, .running, "starting")
        let again = pipeline.snapshot()
        XCTAssertLessThan(again.rawOverall, cut, "the dip this test is about")
        XCTAssertGreaterThanOrEqual(again.overall, cut, "the bar must not move backwards")

        pipeline.set(.split, .done)
        pipeline.set(.compile, .running, "preparing style")
        let preparing = pipeline.snapshot().overall
        pipeline.detail(.compile, "0/13 tile(s)", fraction: 0)
        XCTAssertEqual(pipeline.snapshot().overall, preparing, "nothing measured, nothing counted")
        pipeline.detail(.compile, "13/13 tile(s)", fraction: 0.9)
        XCTAssertGreaterThan(pipeline.snapshot().overall, preparing)
    }

    func testADegreeTwoRegionsShareIsOneContourCell() {
        let south = BBox(minLon: 30, minLat: 45.0, maxLon: 31, maxLat: 45.52)
        let north = BBox(minLon: 30, minLat: 45.28, maxLon: 31, maxLat: 46)
        let elsewhere = BBox(minLon: 31, minLat: 45, maxLon: 32, maxLat: 46)
        let cells = BuildPipeline.oneCellPerDegree([south, north, elsewhere])
        XCTAssertEqual(cells.count, 2)
        XCTAssertEqual(cells.first?.minLat, 45.0)
        XCTAssertEqual(cells.first?.maxLat, 46)
    }
}
