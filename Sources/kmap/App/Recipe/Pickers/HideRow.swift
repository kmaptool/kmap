import Foundation

enum HideRow {
    case heading(category: String)
    case feature(HideableFeature)

    var feature: HideableFeature? {
        if case .feature(let feature) = self { return feature }
        return nil
    }

    /// By category, each with its heading.
    static func all(of features: [HideableFeature]) -> [HideRow] {
        HideableFeatures.categories.flatMap { category -> [HideRow] in
            let group = features.filter { $0.category == category }
            return group.isEmpty ? [] : [.heading(category: category)] + group.map(HideRow.feature)
        }
    }
}
