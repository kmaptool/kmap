import Foundation

/// The text typed into a field or a prompt, with the colour picker.
struct TypedDraft {
    var text = ""
    var picker: ColourPicker?

    /// - Parameter isColour: with the hint of the picker.
    func hints(isColour: Bool) -> [Hint] {
        if picker != nil {
            return [
                Hint(key: "↑↓←→", label: t("move")),
                Hint(key: Glyph.tab, label: t("grid · sliders · style")),
                Hint(key: Glyph.enter, label: t("take it")),
                Hint(key: "esc", label: t("back to typing"))
            ]
        }
        return [Hint(key: Glyph.enter, label: t("apply"))]
            + (isColour ? [Hint(key: "^P", label: t("pick a colour"))] : [])
            + [Hint(key: "esc", label: t("cancel"))]
    }

    /// - Parameter colours: for the picker, nil for a text that is no colour.
    mutating func take(_ key: KeyEvent, colours: @autoclosure () -> [String]?) -> TypedDraftOutcome {
        if let picker {
            pick(key, in: picker)
            return .typing
        }
        switch key {
        case .ctrl("p"): picker = colours().map { ColourPicker(start: text, palette: $0) }
        case .enter: return .accepted
        case .esc: return .cancelled
        case .ctrl("c"): return .quit
        default: _ = text.type(key)
        }
        return .typing
    }

    mutating func clear() { self = TypedDraft() }

    private mutating func pick(_ key: KeyEvent, in open: ColourPicker) {
        var open = open
        switch open.handle(key) {
        case .chose(let colour):
            text = colour
            picker = nil
        case .cancelled: picker = nil
        case .none: picker = open
        }
    }
}
