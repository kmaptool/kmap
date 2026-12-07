import Foundation

struct BuildContext: Sendable {
    let recipe: BuildRecipe
    let settings: SettingsStore
    let toolchain: Toolchain
    let log: Log
    let board = StageBoard()
    let control = BuildControl()
    let timings = StageTimings()
}
