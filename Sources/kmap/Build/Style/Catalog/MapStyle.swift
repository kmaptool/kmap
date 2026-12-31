import Foundation

/// Rules that turn OSM tags into Garmin types, and the TYP that draws those.
struct MapStyle: Equatable {
    /// For a recipe without a chosen style.
    static var placeholder: MapStyle {
        MapStyle(
            id: "plain",
            name: "Plain",
            summary: "",
            origin: .builtin,
            styleDirectory: StyleFolders.base,
            typURL: nil,
            familyID: FamilyID.first,
            productID: 1
        )
    }

    let id: String
    let name: String
    let summary: String
    let origin: StyleOrigin
    /// Nil is mkgmap's own rules.
    let styleDirectory: URL?
    let typURL: URL?
    let familyID: Int
    let productID: Int

    var hasTYP: Bool { typURL != nil }
    /// The TYP file, if deleted since the list was read.
    var missingFile: URL? { typURL.flatMap { FileTools.exists($0) ? nil : $0 } }
    /// Nil outside the library, where a style is read-only.
    var libraryFile: URL? { typURL.flatMap { TypLibrary.mayWrite(to: $0) ? $0 : nil } }

    static func == (a: MapStyle, b: MapStyle) -> Bool { a.id == b.id }
}
