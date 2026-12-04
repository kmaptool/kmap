import XCTest

@testable import kmap

final class ZoomWiringTests: XCTestCase {
    @MainActor
    func testTheRecipeCarriesTheChosenPlan() async {
        let settings = SettingsStore()
        var mine = ZoomPlan(id: "mine", name: "Mine", levelsID: LevelsProfile.smooth.id)
        mine.setWindow(.init(finest: 1, coarsest: 3), for: ZoomFamily.all.first(where: { $0.id == "woodland" })!)
        let saved = settings.copyZoomPlan(mine, named: "Wiring test")
        defer { settings.deleteZoomPlan(saved.id) }

        var choices = BuildChoices()
        choices.levelsID = LevelsProfile.smooth.id
        choices.zoomPlanID = saved.id

        let region = Region(
            id: "x",
            name: "X",
            parentID: nil,
            pbfURL: nil,
            bbox: BBox(minLon: 0, minLat: 0, maxLon: 1, maxLat: 1),
            boxes: [],
            childIDs: []
        )
        let style = MapStyle(
            id: "plain",
            name: "Plain",
            summary: "",
            origin: .builtin,
            styleDirectory: nil,
            typURL: nil,
            familyID: 1,
            productID: 1
        )
        var recipe = BuildRecipe(
            region: region,
            style: style,
            outputDirectory: URL(fileURLWithPath: "/tmp/out")
        )
        recipe.apply(choices, style: nil, regionCodePage: 0, plans: settings.zoomPlans)
        XCTAssertEqual(recipe.zoomPlan.id, saved.id)
        XCTAssertEqual(recipe.zoomPlan.window(ZoomFamily.all.first(where: { $0.id == "woodland" })!)?.rungs, 1...3)

        settings.deleteZoomPlan(saved.id)
        recipe.apply(choices, style: nil, regionCodePage: 0, plans: settings.zoomPlans)
        XCTAssertTrue(recipe.zoomPlan.isBuiltin)
    }
}
