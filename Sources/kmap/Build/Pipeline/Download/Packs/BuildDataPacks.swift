import Foundation

enum BuildDataPacks {
    /// Boundaries go with the index, which alone passes `--bounds`.
    static func wanted(by recipe: BuildRecipe) -> [DataPack] {
        (recipe.generateSea ? [.sea] : []) + (recipe.searchIndex ? [.bounds] : [])
    }
}
