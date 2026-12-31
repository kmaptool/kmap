import Foundation

/// A type: the look by day and by night, the code, the name, the tags and the state. A fold is 1
/// line for a run of free codes.
struct TypeBrowserRow {
    private static let hexWidth = 8
    private static let foldRangeWidth = 14
    private static let nameWidth = 10...28
    private static let leastTagWidth = 4

    let row: StyleTypeRow
    let fold: TypeRowFolding.Span?
    let isSelected: Bool
    let russian: Bool
    /// Without a look in the TYP on purpose.
    let isLeftOut: Bool
    let theme: Theme

    private var bg: Color { isSelected ? theme.selectionBg : theme.appBg }
    private var faint: Style { Style(fg: theme.faint(on: bg), bg: bg) }
    private var sampleWidth: Int { row.kind == .line ? 10 : 2 }

    private var state: (text: String, tone: Color) {
        let faint = theme.faint(on: bg)
        switch (row.isStyled, row.isEmitted) {
        case (false, false): return (t("free"), faint)
        case (false, true) where isLeftOut: return (t("device default, on purpose"), faint)
        case (false, true): return (t("device default"), theme.warn)
        case (true, false): return (t("never emitted"), faint)
        case (true, true):
            return (row.meaningCount > 1 ? tn("%d meanings", row.meaningCount) : "", theme.dim)
        }
    }

    func draw(into s: Surface, rect: Rect) {
        let y = rect.y
        s.fill(rect, Style(fg: theme.text, bg: bg))
        var x = s.text(rect.x, y, Widgets.marker(isSelected), Style(fg: theme.accent, bg: bg))
        if row.isStyled, fold == nil {
            drawSample(night: false, into: s, x: x, y: y)
            drawSample(night: true, into: s, x: x + sampleWidth + 1, y: y)
        }
        x += sampleWidth * 2 + 2

        if let fold {
            s.text(x, y, "\(row.hex)–\(TypeMeaning.hex(fold.last))", faint)
            s.text(x + Self.foldRangeWidth, y, tn("%d free code(s) — ⏎ unfolds them", fold.count), faint)
            return
        }

        s.text(x, y, row.hex, row.isStyled ? Style(fg: theme.text, bg: bg) : faint)
        x += Self.hexWidth
        let nameWidth = min(Self.nameWidth.upperBound, max(Self.nameWidth.lowerBound, rect.w / 3))
        let name = truncate(row.name(preferringRussian: russian), to: nameWidth)
        s.text(x, y, name, Style(fg: isSelected ? theme.selectionFg : theme.text, bg: bg, bold: isSelected))
        x += nameWidth + 1

        let (state, tone) = state
        let room = rect.maxX - x - (state.isEmpty ? 0 : state.count + 2)
        if room > Self.leastTagWidth {
            s.text(x, y, truncate(row.tagColumn(preferringRussian: russian), to: room), faint)
        }
        s.textRight(rect.maxX, y, state, Style(fg: tone, bg: bg))
    }

    /// In the lower half of the row, to keep the rows apart. A missing night is blank.
    private func drawSample(night: Bool, into s: Surface, x: Int, y: Int) {
        Widgets.halfRow(s, x: x, y: y, colours: sample(night: night), background: bg)
    }

    /// A colour per cell, nil for a clear one.
    private func sample(night: Bool) -> [Color?] {
        guard let section = row.section else { return [] }
        if let picture = night ? section.nightPicture : section.picture, !picture.isBlank {
            return Widgets.colourRow(picture, width: sampleWidth, on: bg)
        }
        guard row.kind != .point else { return [] }
        let slots = night ? section.colourSlots.night : section.colourSlots.day
        guard let fill = slots.first?.colour.flatMap(Color.hex) else { return [] }
        return Array(repeating: fill, count: sampleWidth)
    }
}
