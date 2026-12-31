import Foundation

@MainActor
struct MainMenuView {
    private static let menuWidth = 46
    private static let gutter = 3
    private static let leastPanelWidth = 24

    let items: [MainMenuItem]
    let selected: Int

    func draw(into s: Surface, rect: Rect, ctx: AppContext) {
        let theme = ctx.theme
        let title = Style(fg: theme.strong, bg: theme.appBg, bold: true)
        s.text(rect.x, rect.y, "OpenStreetMap \(Glyph.arrowRight) Garmin", title)
        let faint = Style(fg: theme.faint, bg: theme.appBg)
        s.text(rect.x, rect.y + 1, t("contour lines, DEM, and a style of your choosing"), faint)

        let body = Rect(x: rect.x, y: rect.y + 3, w: rect.w, h: rect.h - 3)
        let menuWidth = min(Self.menuWidth, rect.w / 2)
        drawMenu(into: s, rect: Rect(x: body.x, y: body.y, w: menuWidth, h: body.h), theme: theme)
        let x = menuWidth + Self.gutter
        let panel = Rect(x: body.x + x, y: body.y, w: body.w - x, h: body.h)
        if panel.w > Self.leastPanelWidth {
            MainMenuStatusPanel(selected: items[safe: selected], ctx: ctx).draw(into: s, rect: panel)
        }
    }

    /// Notes that do not fit are left out, and then the menu scrolls.
    private func drawMenu(into s: Surface, rect: Rect, theme: Theme) {
        let hasNotes = items.count * 2 <= rect.h
        let rowHeight = hasNotes ? 2 : 1
        let fits = max(1, rect.h / rowHeight)
        let first = min(max(0, selected - fits + 1), max(0, items.count - fits))
        let room = max(0, rect.w - 6)
        for (row, index) in (first..<min(items.count, first + fits)).enumerated() {
            let y = rect.y + row * rowHeight
            guard y + rowHeight - 1 < rect.maxY else { break }
            let item = items[index]
            let isSelected = index == selected
            let bg = isSelected ? theme.selectionBg : theme.appBg
            let faint = theme.faint(on: bg)
            if isSelected {
                s.fill(Rect(x: rect.x, y: y, w: rect.w, h: rowHeight), Style(fg: theme.text, bg: bg))
                s.vline(rect.x, y, rowHeight, Glyph.bar, Style(fg: theme.accent, bg: bg))
            }
            s.text(rect.x + 2, y, item.key, Style(fg: isSelected ? theme.accent : faint, bg: bg, bold: isSelected))
            let label = Style(fg: isSelected ? theme.selectionFg : theme.text, bg: bg, bold: isSelected)
            s.text(rect.x + 5, y, truncate(item.label, to: room), label)
            if hasNotes { s.text(rect.x + 5, y + 1, truncate(item.note, to: room), Style(fg: faint, bg: bg)) }
        }
    }
}
