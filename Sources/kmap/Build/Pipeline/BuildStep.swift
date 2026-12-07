import Foundation

/// A piece of a build, reading the recipe, the log and the board from its context.
protocol BuildStep: Sendable {
    var context: BuildContext { get }
}

extension BuildStep {
    var recipe: BuildRecipe { context.recipe }
    var settings: SettingsStore { context.settings }
    var toolchain: Toolchain { context.toolchain }
    var log: Log { context.log }
    var board: StageBoard { context.board }
    var control: BuildControl { context.control }
    var timings: StageTimings { context.timings }
    var workDirectory: URL { context.recipe.workDirectory }
}
