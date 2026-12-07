import Foundation

struct RecipeCheck {
    let recipe: BuildRecipe

    /// What mkgmap would stop on only at the compile.
    func run() throws {
        guard CodePage.mkgmapTakes.contains(recipe.codePage) else { throw BuildError.unknownCodePage(recipe.codePage) }
        guard BuildRecipe.familyIDRange.contains(recipe.familyID) else {
            throw BuildError.familyIDOutOfRange(recipe.familyID)
        }
        guard BuildRecipe.isProductName(recipe.productName) else {
            throw BuildError.badProductName
        }
        let unknown = recipe.unknownElevationSources
        guard unknown.isEmpty else { throw BuildError.unknownElevationSource(unknown.joined(separator: ", ")) }
    }
}
