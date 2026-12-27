import Foundation

/// What can be left off the map.
struct HideableFeature: Equatable {
    let id: String
    let name: String
    let category: String

    /// What hiding it costs. May be empty.
    let note: String
    /// As `key=value`, for the custom POI file.
    let tags: [String]
    /// Exact lines of mkgmap's style, and what replaces them.
    let substitutions: [(file: String, old: String, new: String)]

    /// `name` and `category` are the catalogue's own text, in English.
    var localizedName: String { HideableNames.name(id: id, english: name) }
    var localizedCategory: String { HideableNames.category(category) }

    static func == (a: HideableFeature, b: HideableFeature) -> Bool { a.id == b.id }
}
