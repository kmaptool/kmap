import Foundation

/// Patterns for the `~` of mkgmap.
enum JavaPattern {
    /// A name with a word that starts with `stem`: "Old Wells", not "Maxwell". `u` and `U` make
    /// Java read Cyrillic.
    static func nameSaying(_ stem: String) -> String { "name ~ '(?iuU).*\\b\(stem).*'" }

    static func literal(_ text: String) -> String {
        text.map { $0.isLetter || $0.isNumber || $0 == " " || $0 == "-" ? String($0) : "[\($0)]" }.joined()
    }
}
