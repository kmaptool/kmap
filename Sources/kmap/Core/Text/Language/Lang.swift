import Foundation

/// A language of the interface. That of the map labels is `LabelLanguage`.
enum Lang: String, CaseIterable, Codable {
    case en, ru

    /// In the language itself.
    var nativeName: String {
        switch self {
        case .en: return "English"
        case .ru: return "Русский"
        }
    }

    /// The first of `preferred` that the interface has, by the language alone, or English.
    static func fromSystem(_ preferred: [String] = Locale.preferredLanguages) -> Lang {
        for tag in preferred {
            let base = tag.split(whereSeparator: { $0 == "-" || $0 == "_" }).first
            if let match = base.flatMap({ Lang(rawValue: $0.lowercased()) }) { return match }
        }
        return .en
    }
}
