import Foundation

@MainActor
struct PixelEditorView {
    let screen: PixelEditorScreen
    let theme: Theme

    private var picture: PixelDrawing { screen.picture }

    func draw(into s: Surface, rect: Rect) {
        let shown = picture.shown
        var facts = "\(shown.width)×\(shown.height), " + tn("%d colour(s)", shown.palette.count)
        if picture.showsNight { facts += "  ·  " + t("night — same drawing, its own colours") }
        if picture.isDirty { facts += "  ·  " + t("unsaved") }
        s.text(rect.x, rect.y, facts, Style(fg: picture.isDirty ? theme.warn : theme.dim, bg: theme.appBg))

        screen.layout.fit(shown, in: rect, cursor: screen.cursor, selected: screen.selected)
        let grid = PixelGrid(shown)
        PixelCanvas(
            picture: shown,
            grid: grid,
            layout: screen.layout,
            cursor: screen.cursor,
            isFocused: screen.focus == .canvas,
            theme: theme
        ).draw(into: s)
        PixelPalette(
            picture: shown,
            layout: screen.layout,
            selected: screen.selected,
            isFocused: screen.focus == .palette,
            theme: theme
        ).draw(into: s, right: rect.maxX)

        let y = screen.layout.readoutY
        if y >= rect.y, y < rect.maxY {
            drawReadout(shown, grid: grid, into: s, x: rect.x, y: y)
            if y + 1 < rect.maxY { drawLastRow(into: s, rect: Rect(x: rect.x, y: y + 1, w: rect.w, h: 1)) }
        }
        screen.draft.picker?.render(into: s, rect: rect, theme: theme)
    }

    /// The colour of the pixel at the cursor.
    private func drawReadout(_ shown: XpmBlock, grid: PixelGrid, into s: Surface, x: Int, y: Int) {
        guard let index = grid.rows[safe: screen.cursor.y]?[safe: screen.cursor.x] else { return }
        let colour = shown.palette[safe: index]?.colour
        let place = String(format: "%3d,%-3d ", screen.cursor.x, screen.cursor.y)
        var x = s.text(x, y, place, Style(fg: theme.dim, bg: theme.appBg))
        x = Widgets.swatch(s, x: x, y: y, colour: colour, width: 3, theme: theme) + 1
        x = s.text(x, y, colour ?? t("none"), Style(fg: theme.text, bg: theme.appBg)) + 2
        s.text(
            x,
            y,
            t("colour %d of %d", index + 1, shown.palette.count),
            Style(fg: theme.faint, bg: theme.appBg)
        )
    }

    private func drawLastRow(into s: Surface, rect: Rect) {
        let label: String, hint: String
        switch screen.prompt {
        case nil:
            screen.notice.draw(into: s, rect: rect, theme: theme)
            return
        case .confirmDiscard:
            let question = t("unsaved changes — leave anyway? (y/n)")
            Notice.draw(question, Style(fg: theme.warn, bg: theme.appBg), into: s, rect: rect)
            return
        case .addColour: (label, hint) = (t("New colour:"), t("#RRGGBB or none"))
        case .changeColour(let index): (label, hint) = (t("Colour %d becomes:", index + 1), t("#RRGGBB or none"))
        case .size: (label, hint) = (t("Size:"), PixelSize.rule)
        }
        let labelStyle = Style(fg: theme.text, bg: theme.appBg)
        let row = Rect(x: rect.x, y: rect.y, w: max(0, rect.w - Text.cellWidth(hint) - 1), h: 1)
        DraftLine.draw(s, label + " ", draft: screen.draft.text, rect: row, labelStyle: labelStyle, theme: theme)
        s.textRight(rect.maxX, rect.y, hint, Style(fg: theme.faint, bg: theme.appBg))
    }
}
