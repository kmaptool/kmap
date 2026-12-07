import Foundation

struct Relief: Sendable {
    let ground: ElevationGround
    let store: ElevationStore
    let outline: DEMOutline

    init(_ recipe: BuildRecipe) {
        ground = ElevationGround(recipe)
        store = ElevationStore(sources: ElevationSources(recipe.demSources), ground: ground)
        outline = DEMOutline(regions: recipe.regions, workDirectory: recipe.workDirectory)
    }
}
