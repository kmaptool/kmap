import XCTest

@testable import kmap

enum PipelineFixture {
    static func pipeline(
        workRoot: URL? = nil,
        regions: Int = 1,
        _ change: (inout BuildRecipe) -> Void = { _ in }
    ) -> BuildPipeline {
        let settings = SettingsStore()
        return BuildPipeline(
            recipe: recipe(workRoot: workRoot, regions: regions, change),
            settings: settings,
            toolchain: Toolchain(settings: settings)
        )
    }

    static func context(
        workRoot: URL? = nil,
        regions: Int = 1,
        _ change: (inout BuildRecipe) -> Void = { _ in }
    ) -> BuildContext { context(recipe(workRoot: workRoot, regions: regions, change)) }

    static func context(
        _ recipe: BuildRecipe,
        settings: SettingsStore = SettingsStore(),
        log: Log = Log()
    ) -> BuildContext {
        return BuildContext(recipe: recipe, settings: settings, toolchain: Toolchain(settings: settings), log: log)
    }

    static func recipe(
        workRoot: URL? = nil,
        regions: Int = 1,
        _ change: (inout BuildRecipe) -> Void = { _ in }
    ) -> BuildRecipe {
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
        var recipe = BuildRecipe(
            region: region,
            style: style,
            outputDirectory: URL(fileURLWithPath: NSTemporaryDirectory())
        )
        if let workRoot { recipe.workRoot = workRoot }
        recipe.extraRegions = (1..<max(1, regions)).map {
            Region(
                id: "continent/region-\($0)",
                name: "Region \($0)",
                parentID: nil,
                pbfURL: nil,
                bbox: .empty,
                boxes: []
            )
        }
        change(&recipe)
        return recipe
    }
}
