import Foundation

struct TypeFieldRow {
    let field: TypeEditField
    let section: TypSection
    let columns: TypeEditColumns
    let isSelected: Bool
    let onNight: Bool
    /// The text being typed into this field.
    let draft: String?
    let theme: Theme

    private var bg: Color { isSelected ? theme.selectionBg : theme.appBg }
    private var strong: Style { Style(fg: theme.text, bg: bg) }

    /// A point with a night picture has the night colours in it.
    private var canAddNight: Bool { section.kind != .point || section.nightXpm == nil }

    private var name: String {
        switch field {
        case .picture: t("Drawing")
        case .drawPicture: t("Draw")
        case .addNight: t("Night version")
        case .colourPair(let role, _, _): role
        case .fontStyle: t("Label size")
        case .labelColour: t("Label colour")
        case .label(_, let name): name
        }
    }

    func draw(into s: Surface, rect: Rect) {
        s.fill(rect, strong)
        s.text(rect.x, rect.y, Widgets.marker(isSelected), Style(fg: theme.accent, bg: bg))
        let label = truncate(name, to: columns.label - 1)
        s.text(rect.x + columns.dayX - columns.label, rect.y, label, Style(fg: theme.dim, bg: bg))

        switch field {
        case .picture:
            let picture = section.picture.map {
                "\($0.width)×\($0.height), " + tn("%d colour(s)", $0.declaredColours)
            }
            drawValue(picture ?? t("solid colours, no pattern"), strong, hint: t("borrow one"), into: s, rect: rect)
        case .drawPicture:
            let what =
                section.picture == nil
                ? t("start a pattern from this type's own colour") : t("pixel by pixel, with the pointer")
            drawValue(what, strong, hint: t("open the editor"), into: s, rect: rect)
        case .addNight:
            let none = t("none — the day drawing is used after dark")
            drawValue(none, Style(fg: theme.warn, bg: bg), hint: t("start one"), into: s, rect: rect)
        case .fontStyle:
            let style = section.fontStyle.flatMap { $0.isEmpty ? nil : $0 }
            drawValue(
                style ?? t("whatever the device uses"),
                Style(fg: style == nil ? theme.faint(on: bg) : theme.text, bg: bg),
                hint: t("next"),
                into: s,
                rect: rect
            )
        case .colourPair(_, let day, let night):
            drawColour(day.colour, isNight: false, into: s, rect: rect)
            if let night {
                drawColour(night.colour, isNight: true, into: s, rect: rect)
            } else {
                drawNoNight(into: s, rect: rect)
            }
        case .labelColour:
            drawColour(section.dayLabelColour, isNight: false, into: s, rect: rect)
            drawColour(section.nightLabelColour, isNight: true, into: s, rect: rect)
        case .label(let language, _): drawLabel(section.label(language: language), into: s, rect: rect)
        }
    }

    /// The hint is dropped where both do not fit.
    private func drawValue(_ text: String, _ style: Style, hint: String, into s: Surface, rect: Rect) {
        let x = rect.x + columns.dayX
        let hint = "⏎ " + hint
        let room = rect.maxX - x - hint.count - 2
        let hasHint = room > 8
        s.text(x, rect.y, truncate(text, to: max(0, hasHint ? room : rect.maxX - x)), style)
        if hasHint { s.textRight(rect.maxX, rect.y, hint, Style(fg: theme.faint(on: bg), bg: bg)) }
    }

    private func drawLabel(_ label: String?, into s: Surface, rect: Rect) {
        let x = rect.x + columns.dayX
        let room = max(0, rect.maxX - x - 1)
        let text = draft.map { DraftLine.tail($0, width: room) } ?? truncate(label ?? "—", to: room)
        let end = s.text(x, rect.y, text, Style(fg: theme.strong, bg: bg, bold: draft != nil))
        if draft != nil { drawCursor(into: s, x: end, y: rect.y) }
    }

    private func drawColour(_ colour: String?, isNight: Bool, into s: Surface, rect: Rect) {
        let isFocused = isSelected && onNight == isNight
        let draft = isFocused ? draft : nil
        let start = rect.x + (isNight ? columns.nightX : columns.dayX)
        var x = s.text(start, rect.y, isFocused ? "▸" : " ", Style(fg: theme.accent, bg: bg, bold: isFocused))
        let shown = draft ?? colour
        // A typed colour may have an alpha of 0.
        let sample = if let typed = draft.flatMap(TypedColour.init) { typed.value } else { shown }
        x = Widgets.swatch(s, x: x, y: rect.y, colour: sample, width: 3, theme: theme, ground: bg) + 1
        // The night colour is beside that of the day.
        let end = isNight ? rect.maxX : min(rect.maxX, rect.x + columns.nightX - 1)
        let room = max(0, end - x - (draft == nil ? 0 : 1))
        let cursor = s.text(
            x,
            rect.y,
            draft.map { DraftLine.tail($0, width: room) } ?? truncate(shown ?? t("none"), to: room),
            Style(fg: shown == nil ? theme.faint(on: bg) : theme.strong, bg: bg, bold: draft != nil)
        )
        if draft != nil { drawCursor(into: s, x: cursor, y: rect.y) }
    }

    private func drawNoNight(into s: Surface, rect: Rect) {
        let isFocused = isSelected && onNight
        let x = rect.x + columns.nightX + 1
        s.text(
            x,
            rect.y,
            truncate(isFocused && canAddNight ? "— ⏎ " + t("add one") : "—", to: max(0, rect.maxX - x)),
            Style(fg: isFocused ? theme.accent : theme.faint(on: bg), bg: bg)
        )
    }

    private func drawCursor(into s: Surface, x: Int, y: Int) {
        s.put(x, y, "▏", Style(fg: theme.accent, bg: bg))
    }
}
