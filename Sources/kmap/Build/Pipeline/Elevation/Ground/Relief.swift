import Foundation

struct Relief: Sendable {
    let ground: ElevationGround
    let store: ElevationStore
    let outline: DEMOutline
    /// The cells that no source publishes and that may be sea. mkgmap names those with land.
    let unsure = Locked<Set<DegreeCell>>([])

    init(_ context: BuildContext) {
        let recipe = context.recipe
        ground = ElevationGround(context)
        store = ElevationStore(sources: ElevationSources(DEMSourceList(recipe.demSources)), ground: ground)
        outline = DEMOutline(outlines: context.outlines, workDirectory: recipe.workDirectory)
    }
}
