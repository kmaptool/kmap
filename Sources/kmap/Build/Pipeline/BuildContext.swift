import Foundation

struct BuildContext: Sendable {
    let recipe: BuildRecipe
    let settings: SettingsStore
    let toolchain: Toolchain
    let log: Log
    let board = StageBoard()
    let control = BuildControl()
    let timings = StageTimings()
    let outlines: RegionOutlines

    init(recipe: BuildRecipe, settings: SettingsStore, toolchain: Toolchain, log: Log) {
        self.recipe = recipe
        self.settings = settings
        self.toolchain = toolchain
        self.log = log
        outlines = RegionOutlines(of: recipe.regions, log: log)
    }
}
