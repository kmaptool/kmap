import Foundation

/// The words kmap writes onto the map, in English and Russian, from `Assets/style-words.txt`.
struct StyleWords {
    /// `<key>|<english>|<russian>`.
    static let table: [String: (en: String, ru: String)] = {
        var out: [String: (en: String, ru: String)] = [:]
        for raw in StyleAssets.styleWords.split(separator: "\n", omittingEmptySubsequences: true) {
            let line = raw.trimmingCharacters(in: .whitespaces)
            guard !line.isEmpty, !line.hasPrefix("#") else { continue }
            let parts = line.split(
                separator: "|",
                maxSplits: 2,
                omittingEmptySubsequences: false
            ).map(String.init)
            guard parts.count == 3 else { continue }
            out[parts[0]] = (en: parts[1], ru: parts[2])
        }
        return out
    }()

    let cyrillic: Bool

    /// A key that is not there comes back as itself.
    func callAsFunction(_ key: String) -> String {
        guard let pair = StyleWords.table[key] else {
            assertionFailure("style-words.txt has no entry for \(key)")
            return key
        }
        return cyrillic ? pair.ru : pair.en
    }

    /// For the repair labels, whose keys are OSM values.
    static func knows(_ key: String) -> Bool { table[key] != nil }
}
