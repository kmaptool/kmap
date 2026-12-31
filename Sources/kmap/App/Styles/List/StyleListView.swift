import Foundation

@MainActor
struct StyleListView {
    /// With the last row, for the message.
    private static let summaryRows = 6

    let screen: StyleListScreen
    let defaultID: String
    let theme: Theme

    func draw(into s: Surface, rect: Rect) {
        let faint = Style(fg: theme.faint, bg: theme.appBg)
        let explanation = t(
            "A style is two things: the rules that turn OSM tags into Garmin types, "
                + "and a TYP file that says how those types are drawn. kmap ships the "
                + "rules; the look comes from your library."
        )
        var top = Paragraph.draw(s, explanation, x: rect.x, y: rect.y, width: rect.w, style: faint) + 1
        let styles = screen.matching
        if screen.search.showing {
            screen.search.draw(
                into: s,
                rect: Rect(x: rect.x, y: top, w: rect.w, h: 1),
                trailing: t("%d of %d", styles.count, screen.styles.count),
                trailingStyle: faint,
                theme: theme
            )
            top += 1
        }
        if styles.isEmpty {
            s.text(rect.x, top, screen.styles.isEmpty ? t("no styles found") : screen.search.nothingMatches, faint)
        } else {
            drawList(styles, into: s, rect: Rect(x: rect.x, y: top, w: rect.w, h: rect.maxY - top))
        }
        drawLastRow(into: s, rect: rect)
        screen.restoring?.render(into: s, rect: rect, theme: theme)
    }

    private func drawList(_ styles: [MapStyle], into s: Surface, rect: Rect) {
        let height = max(1, rect.h - Self.summaryRows)
        let window = screen.list.window(count: styles.count, visible: height)
        for (row, index) in window.enumerated() {
            let style = styles[index]
            let isDefault = StyleCatalog.isID(defaultID, of: style)
            let isOwn = style.libraryFile != nil
            Widgets.row(
                s,
                rect: Rect(x: rect.x, y: rect.y + row, w: rect.w - 1, h: 1),
                y: rect.y + row,
                text: style.name,
                trailing: isDefault ? t("default") : (isOwn ? t("yours") : ""),
                theme: theme,
                selected: index == screen.list.selected,
                leading: isDefault ? "\(Glyph.dot) " : "  "
            )
        }
        Widgets.scrollHint(
            s,
            rect: Rect(x: rect.x, y: rect.y, w: rect.w, h: height),
            offset: screen.list.offset,
            count: styles.count,
            visible: height,
            theme: theme
        )
        let y = rect.y + window.count + 1
        guard let style = styles[safe: screen.list.selected], y + 1 < rect.maxY else { return }
        drawDetail(of: style, into: s, rect: Rect(x: rect.x, y: y, w: rect.w, h: rect.maxY - y))
    }

    private func drawDetail(of style: MapStyle, into s: Surface, rect: Rect) {
        s.hline(rect.x, rect.y, rect.w, Glyph.h, Style(fg: theme.rule, bg: theme.appBg))
        let y = Paragraph.draw(
            s,
            t(style.summary),
            x: rect.x,
            y: rect.y + 1,
            width: rect.w,
            style: Style(fg: theme.text, bg: theme.appBg),
            maxY: rect.maxY
        )
        guard let file = style.origin.file, y < rect.maxY else { return }
        s.text(rect.x, y, truncate(PathText.display(file), to: rect.w), Style(fg: theme.faint, bg: theme.appBg))
    }

    /// The question, the typed name, or the message.
    private func drawLastRow(into s: Surface, rect: Rect) {
        if let style = screen.deleting?.subject {
            let danger = Style(fg: theme.danger, bg: theme.appBg, bold: true)
            Notice.draw(t("delete %@? the file goes for good  (y/n)", style.name), danger, into: s, rect: rect)
        } else if screen.renaming != nil {
            DraftLine.draw(
                s,
                t("rename to") + ": ",
                draft: screen.name.text,
                rect: Rect(x: rect.x, y: rect.maxY - 1, w: rect.w, h: 1),
                labelStyle: Style(fg: theme.text, bg: theme.appBg),
                theme: theme
            )
        } else {
            screen.notice.draw(into: s, rect: rect, theme: theme)
        }
    }
}
