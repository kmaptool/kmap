import Foundation

/// A field being typed, by day or by night.
struct TypeFieldEdit {
    let field: TypeEditField
    let isNight: Bool
    private let old: String?

    /// Nil for a field that is not typed, and for a colour missing in the file.
    init?(_ field: TypeEditField, isNight: Bool, in section: TypSection) {
        self.field = field
        self.isNight = isNight
        switch field {
        case .colourPair(_, let day, let night):
            guard let slot = isNight ? night : day else { return nil }
            old = slot.colour
        case .labelColour: old = Self.labelColour(of: section, isNight: isNight)
        case .label(let language, _): old = section.label(language: language)
        case .picture, .drawPicture, .addNight, .fontStyle: return nil
        }
    }

    /// The initial text.
    var start: String { old ?? (field.isColour ? t("none") : "") }

    func write(_ text: String, to change: TypeSectionChange) throws {
        let value = text.trimmingCharacters(in: .whitespaces)
        switch field {
        case .colourPair(_, let day, let night):
            if let slot = isNight ? night : day { try change.setColour(value, of: slot) }
        case .labelColour: try change.setLabelColour(value, night: isNight, over: old)
        case .label(let language, _): try change.setLabel(value, language: language, over: old)
        case .picture, .drawPicture, .addNight, .fontStyle: break
        }
    }

    /// False where another program has changed the value.
    func isCurrent(in section: TypSection) -> Bool {
        guard let now = TypeEditField.all(of: section).first(where: { $0.id == field.id }) else { return false }
        switch (field, now) {
        case (.colourPair(_, let day, let night), .colourPair(_, let dayNow, let nightNow)):
            return isNight ? night == nightNow : day == dayNow
        case (.label(let language, _), _): return section.label(language: language) == old
        case (.labelColour, _): return Self.labelColour(of: section, isNight: isNight) == old
        default: return true
        }
    }

    private static func labelColour(of section: TypSection, isNight: Bool) -> String? {
        isNight ? section.nightLabelColour : section.dayLabelColour
    }
}
