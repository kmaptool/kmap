import Foundation

enum ColourWord {
    /// The word of the interface, or `none` of the TYP source.
    static func isNone(_ text: String) -> Bool {
        let value = text.trimmingCharacters(in: .whitespaces).lowercased()
        return value == "none" || value == t("none").lowercased()
    }
}
