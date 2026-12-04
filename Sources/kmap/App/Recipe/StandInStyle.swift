import Foundation

extension MapStyle {
    static var standIn: MapStyle {
        MapStyle(
            id: "plain",
            name: "Plain",
            summary: "",
            origin: .builtin,
            styleDirectory: StyleFolders.base,
            typURL: nil,
            familyID: BuildRecipe.defaultFamilyID,
            productID: 1
        )
    }
}
