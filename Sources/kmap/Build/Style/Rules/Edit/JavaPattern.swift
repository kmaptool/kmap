import Foundation

/// Patterns for the `~` of mkgmap.
enum JavaPattern {
    /// A name with a word that starts with `stem`: "Old Wells", not "Maxwell". `u` and `U` make
    /// Java read Cyrillic.
    static func nameSaying(_ stem: String) -> String { "name ~ '(?iuU).*\\b\(stem).*'" }

    /// The condition without the words of `nameSaying`, which are in the language of the map.
    static func withoutStems(_ condition: String) -> String {
        condition.replacing(#/name ~ '\(\?iuU\)\.\*\\b[^']*'/#, with: "name ~ ''")
    }

    /// Of a whole value, as mkgmap matches. Nil for a pattern that is none here.
    static func whole(_ pattern: String) -> NSRegularExpression? {
        // `u` and `U` are always on here, and not known as flags.
        let known = pattern.replacing(#/^\(\?([a-zA-Z]+)\)/#) { "(?\($0.output.1.filter { !"uU".contains($0) }))" }
        return try? NSRegularExpression(pattern: "^(?:\(known))$")
    }

    static func literal(_ text: String) -> String {
        text.map { $0.isLetter || $0.isNumber || $0 == " " || $0 == "-" ? String($0) : "[\($0)]" }.joined()
    }
}
