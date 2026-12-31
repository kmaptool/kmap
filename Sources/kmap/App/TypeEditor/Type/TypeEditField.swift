import Foundation

enum TypeEditField {
    case picture
    /// In the pixel editor.
    case drawPicture
    /// `night` is nil without a night colour in the file.
    case colourPair(role: String, day: TypColourSlot, night: TypColourSlot?)
    /// For a point.
    case addNight
    case label(language: Int, name: String)
    case fontStyle
    case labelColour

    /// Unchanged when the file is read again.
    var id: String {
        switch self {
        case .picture: "picture"
        case .drawPicture: "drawPicture"
        case .colourPair(_, let day, _): "colour \(day.index)"
        case .addNight: "addNight"
        case .label(let language, _): "label \(language)"
        case .fontStyle: "fontStyle"
        case .labelColour: "labelColour"
        }
    }

    var isColour: Bool {
        switch self {
        case .colourPair, .labelColour: true
        default: false
        }
    }

    static func all(of section: TypSection) -> [TypeEditField] {
        var out: [TypeEditField] = [.picture]
        // Also without a picture, as a new drawing starts from the colour.
        if section.kind != .point || section.picture != nil { out.append(.drawPicture) }

        let slots = section.colourSlots
        for (index, day) in slots.day.enumerated() {
            out.append(.colourPair(role: day.role, day: day, night: slots.night[safe: index]))
        }
        if section.kind == .point, section.dayXpm ?? section.xpm != nil, section.nightXpm == nil {
            out.append(.addNight)
        }

        out.append(.label(language: section.englishLanguage, name: t("Name (English)")))
        out.append(.label(language: TypLanguage.russian, name: t("Name (Russian)")))
        out.append(.fontStyle)
        out.append(.labelColour)
        return out
    }
}
