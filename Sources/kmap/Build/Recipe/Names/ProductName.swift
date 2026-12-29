import Foundation

/// The name that a person gives a map.
enum ProductName {
    static let byDefault = "kmap"

    /// With the month and the family id the title fits the header of an `.img`, 50 characters.
    static let limit = 30

    /// Besides Latin letters, digits and spaces. None means anything on a command line or in an
    /// mkgmap args file.
    static let signs = "-_.,'()&+!"

    static var spacedSigns: String { signs.map(String.init).joined(separator: " ") }

    static func allows(_ character: Character) -> Bool {
        guard character.isASCII else { return false }
        return character.isLetter || character.isNumber || character == " " || signs.contains(character)
    }

    /// Empty is the default. ASCII, as the header is; a letter or a digit, so the file has a name.
    static func isValid(_ name: String) -> Bool {
        if name.isEmpty { return true }
        return name.count <= limit
            && name.allSatisfy(allows)
            && name.contains { $0.isLetter || $0.isNumber }
            && name == name.trimmingCharacters(in: .whitespaces)
    }

    /// The name is not repeated: it may be a page long, or hold what a terminal acts on.
    static func refusal(of name: String) -> String? {
        guard !isValid(name) else { return nil }
        if name.count > limit { return "is \(name.count) characters long, the limit is \(limit)" }
        // 1 scalar: a character may have thousands of combining marks.
        if let bad = name.unicodeScalars.first(where: { !$0.isASCII || !allows(Character($0)) }) {
            return "holds \(String(format: "U+%04X", bad.value));"
                + " allowed are Latin letters, digits, spaces and \(spacedSigns)"
        }
        return "needs a letter or a digit"
    }

    /// As the settings and the recipe keep it: empty for the default.
    static func stored(_ name: String) -> String {
        let trimmed = name.trimmingCharacters(in: .whitespaces)
        return trimmed == byDefault ? "" : trimmed
    }
}
