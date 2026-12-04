import Foundation

/// By entry id, not by English name: those come from mkgmap's values, and a rename would lose the
/// translation.
enum HideableNames {
    /// `category|<english>|<russian>` for a heading, `<feature-id>|<russian>` for an entry.
    private static let tables: (categories: [String: String], features: [String: String]) = {
        var categories: [String: String] = [:]
        var features: [String: String] = [:]
        for raw in StyleAssets.hideableRussianNames
            .split(separator: "\n", omittingEmptySubsequences: true)
        {
            let line = raw.trimmingCharacters(in: .whitespaces)
            guard !line.isEmpty, !line.hasPrefix("#") else { continue }
            let parts = line.split(
                separator: "|",
                maxSplits: 2,
                omittingEmptySubsequences: false
            ).map(String.init)
            if parts.count == 3, parts[0] == "category" {
                categories[parts[1]] = parts[2]
            } else if parts.count == 2 {
                features[parts[0]] = parts[1]
            }
        }
        return (categories, features)
    }()

    static var features: [String: String] { tables.features }
    static var categories: [String: String] { tables.categories }

    static func category(_ english: String) -> String {
        guard L10n.current == .ru else { return english }
        return tables.categories[english] ?? english
    }

    static func name(id: String, english: String) -> String {
        guard L10n.current == .ru else { return english }
        return tables.features[id] ?? english
    }
}
