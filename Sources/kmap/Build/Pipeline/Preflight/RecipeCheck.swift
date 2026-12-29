import Foundation

struct RecipeCheck {
    let recipe: BuildRecipe

    /// What mkgmap would stop on only at the compile.
    func run() throws {
        guard CodePage.mkgmapTakes.contains(recipe.codePage) else { throw BuildError.unknownCodePage(recipe.codePage) }
        guard FamilyID.range.contains(recipe.familyID) else {
            throw BuildError.familyIDOutOfRange(recipe.familyID)
        }
        guard ProductName.isValid(recipe.productName) else {
            throw BuildError.badProductName
        }
        if let error = recipe.elevationSourceError { throw error }
    }
}
