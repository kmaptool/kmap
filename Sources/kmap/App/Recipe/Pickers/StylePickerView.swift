import Foundation

@MainActor
struct StylePickerView {
    private static let detailRows = 4
    private static let summaryRows = 2

    let screen: StylePickerScreen
    let theme: Theme

    func draw(into s: Surface, rect: Rect) {
        let styles = screen.matching
        let faint = Style(fg: theme.faint, bg: theme.appBg)
        let top = screen.filter.drawHeader(
            into: s,
            trailing: t("%d of %d", styles.count, screen.styles.count),
            trailingStyle: faint,
            rect: rect,
            y: rect.y,
            theme: theme
        )
        guard !styles.isEmpty else {
            s.text(rect.x, top, screen.filter.nothingMatches, faint)
            return
        }

        let height = max(1, rect.h - 2 - Self.detailRows)
        drawList(styles, into: s, rect: Rect(x: rect.x, y: top, w: rect.w, h: height))
        guard let style = styles[safe: screen.filter.list.selected] else { return }
        drawDetail(of: style, into: s, rect: Rect(x: rect.x, y: top + height, w: rect.w, h: rect.maxY - top - height))
    }

    private func drawList(_ styles: [MapStyle], into s: Surface, rect: Rect) {
        for (row, index) in screen.filter.list.window(count: styles.count, visible: rect.h).enumerated() {
            let style = styles[index]
            Widgets.row(
                s,
                rect: Rect(x: rect.x, y: rect.y + row, w: rect.w - 1, h: 1),
                y: rect.y + row,
                text: style.name,
                trailing: style.hasTYP ? t("family %d", style.familyID) : t("no TYP"),
                theme: theme,
                selected: index == screen.filter.list.selected,
                leading: style.id == screen.current.id ? "\(Glyph.dot) " : "  "
            )
        }
        Widgets.scrollHint(
            s,
            rect: rect,
            offset: screen.filter.list.offset,
            count: styles.count,
            visible: rect.h,
            theme: theme
        )
    }

    private func drawDetail(of style: MapStyle, into s: Surface, rect: Rect) {
        s.hline(rect.x, rect.y, rect.w, Glyph.h, Style(fg: theme.rule, bg: theme.appBg))
        var y = rect.y + 1
        for line in wrapText(t(style.summary), width: rect.w).prefix(Self.summaryRows) {
            guard y < rect.maxY else { return }
            s.text(rect.x, y, line, Style(fg: theme.text, bg: theme.appBg))
            y += 1
        }
        guard case .importedTYP(let url) = style.origin, y < rect.maxY else { return }
        let path = truncateMiddle(PathText.display(url), to: rect.w)
        s.text(rect.x, y, path, Style(fg: theme.faint, bg: theme.appBg))
    }
}
