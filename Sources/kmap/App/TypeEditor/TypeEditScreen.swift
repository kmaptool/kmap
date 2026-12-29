import Foundation

/// Edits 1 type: its colours, drawing and names. Each change is saved at once.
final class TypeEditScreen: Screen {
    var page: Page { Page(style.name, subject: TypeMeaning.hex(code), keys: keys) }

    private var keys: [Hint] {
        if let replacing { return replacing.footerHints }
        if picker != nil {
            return [
                Hint(key: "↑↓←→", label: t("move")),
                Hint(key: Glyph.enter, label: t("take it")),
                Hint(key: "esc", label: t("back to typing"))
            ]
        }
        if let editing {
            // The picker only where a colour is typed.
            let picks: Bool
            switch editing {
            case .colourPair, .labelColour: picks = true
            default: picks = false
            }
            return [Hint(key: Glyph.enter, label: t("apply"))]
                + (picks ? [Hint(key: "^P", label: t("pick a colour"))] : [])
                + [
                    Hint(key: "esc", label: t("cancel"))
                ]
        }
        var hints = [Hint(key: "↑↓", label: t("move"))]
        if case .colourPair = fields[safe: list.selected] {
            hints.append(Hint(key: "←→", label: t("day / night")))
        }
        hints.append(contentsOf: [
            Hint(key: Glyph.enter, label: t("change")),
            Hint(key: "esc", label: t("back"))
        ])
        return hints
    }

    enum Field {
        case picture
        /// In the pixel editor.
        case drawPicture
        /// Night is nil where the file has none, which is not the same as the day's colour.
        case colourPair(role: String, day: TypColourSlot, night: TypColourSlot?)
        /// A point without a night picture.
        case addNight
        case label(language: Int, name: String)
        case fontStyle
        case labelColour

        /// The same after the file is read again.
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
    }

    /// An empty one leaves the size to the device.
    static let fontStyles = ["", "NoLabel", "SmallFont", "NormalFont", "LargeFont"]

    let style: MapStyle
    let kind: MapElementKind
    let code: Int
    let onEdited: () -> Void

    var document: StyleDocument
    var list = ListState()
    var editing: Field?
    var onNight = false
    var draft = ""
    var picker: ColourPicker?
    var message: String?
    var messageIsError = false
    /// The drawing to replace this one with, which cannot be recovered.
    var replacing: Question<XpmBlock>?

    init(
        style: MapStyle,
        kind: MapElementKind,
        code: Int,
        onEdited: @escaping () -> Void
    ) {
        self.style = style
        self.kind = kind
        self.code = code
        self.onEdited = onEdited
        self.document = StyleDocument.load(style)
    }

    var section: TypSection? { document.source?.section(kind, code) }

    var fields: [Field] {
        guard let section else { return [] }
        var out: [Field] = [.picture]
        // A solid type too: the drawing starts from the colour it already uses.
        if section.kind != .point || section.picture != nil { out.append(.drawPicture) }

        let slots = section.colourSlots
        for (index, day) in slots.day.enumerated() {
            out.append(
                .colourPair(
                    role: day.role,
                    day: day,
                    night: slots.night[safe: index]
                )
            )
        }
        if section.kind == .point, section.dayXpm ?? section.xpm != nil, section.nightXpm == nil {
            out.append(.addNight)
        }

        out.append(.label(language: TypLanguage.english, name: t("Name (English)")))
        out.append(.label(language: TypLanguage.russian, name: t("Name (Russian)")))
        out.append(.fontStyle)
        out.append(.labelColour)
        return out
    }
}
