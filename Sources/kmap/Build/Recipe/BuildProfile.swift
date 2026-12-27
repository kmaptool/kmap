import Foundation

/// A named set of build choices, per device or kind of map. It fills in the build form, and is
/// changed only on the profile screen.
struct BuildProfile: Codable, Equatable, Identifiable {
    var id: String
    var name: String
    var choices: BuildChoices

    init(id: String = UUID().uuidString, name: String, choices: BuildChoices = BuildChoices()) {
        self.id = id
        self.name = name
        self.choices = choices
    }

    /// The first profile of a fresh install. Not translated, as it is stored: a name must not
    /// change with the interface language.
    static let firstName = "Default"
    static let firstID = "default"

    /// Latin names first, then Cyrillic, then the rest. By script, not by locale, so that the order
    /// does not change with the interface language.
    static func precedes(_ a: BuildProfile, _ b: BuildProfile) -> Bool {
        let left = script(of: a.name), right = script(of: b.name)
        if left != right { return left < right }
        // In the locale of the alphabet, not of the interface.
        let locale = Locale(identifier: left == 1 ? "ru" : "en")
        let order = a.name.compare(
            b.name,
            options: [.caseInsensitive],
            range: nil,
            locale: locale
        )
        if order != .orderedSame { return order == .orderedAscending }
        return a.id < b.id
    }

    /// 0 for Latin, 1 for Cyrillic, 2 for the rest: digits, signs, other scripts.
    private static func script(of name: String) -> Int {
        guard let first = name.trimmingCharacters(in: .whitespaces).unicodeScalars.first
        else { return 2 }
        switch first.value {
        case 0x0000...0x024F where first.properties.isAlphabetic: return 0
        case 0x0400...0x04FF: return 1
        default: return 2
        }
    }
}
