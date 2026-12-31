import Foundation

@testable import kmap

/// The build form of an unnamed region, in the style `plain`.
@MainActor
enum RecipeFormFixture {
    static let plain = MapStyle(
        id: "plain",
        name: "Plain",
        summary: "",
        origin: .builtin,
        styleDirectory: nil,
        typURL: nil,
        familyID: 6324,
        productID: 1
    )

    static func form(_ mode: RecipeFormMode = .profile) -> RecipeForm {
        let region = Region(id: "", name: "", parentID: nil, pbfURL: nil, bbox: .empty, boxes: [])
        let output = URL(fileURLWithPath: "/tmp")
        return RecipeForm(mode: mode, recipe: BuildRecipe(region: region, style: plain, outputDirectory: output))
    }

    static func text(_ field: RecipeField, in form: RecipeForm) -> String {
        RecipeFieldValue(form: form, hasOwnPlans: false, width: .max).text(field)
    }
}
