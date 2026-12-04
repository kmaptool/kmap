import Foundation

/// Rules that turn OSM tags into Garmin types, and the TYP that draws those.
struct MapStyle: Equatable {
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

    static func == (a: MapStyle, b: MapStyle) -> Bool { a.id == b.id }
}
