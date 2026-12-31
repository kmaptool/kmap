import Foundation

@MainActor
struct TypeBrowserView {
    /// The rows of the list left beside the detail pane.
    private static let leastListRows = 8

    let screen: TypeBrowserScreen
    let theme: Theme

    private var document: StyleDocument { screen.document }

    private var summary: String {
        guard document.isReadable else { return t("TYP not readable") }
        let coverage = document.coverage(screen.kind)
        var parts = [t("%d styled", coverage.both), t("%d not", coverage.unstyled.count)]
        if !coverage.deliberate.isEmpty { parts.append(t("%d by choice", coverage.deliberate.count)) }
        parts.append(t("%d unused", coverage.unused.count))
        return parts.joined(separator: " · ")
    }

    func draw(into s: Surface, rect: Rect) {
        let folding = screen.folding
        let shown = folding.rows
        drawHeader(shown: shown.count, into: s, rect: rect)

        let top = rect.y + 3
        guard !shown.isEmpty else {
            let isSearch = !screen.search.query.isEmpty
            s.text(
                rect.x,
                top,
                isSearch ? screen.search.nothingMatches : t("nothing here — the rule set has not been unpacked yet"),
                Style(fg: theme.faint, bg: theme.appBg)
            )
            return
        }

        let pane = TypeDetailPane(document: document, kind: screen.kind)
        let paneRows =
            screen.showsDetail
            ? pane.rows(for: shown[safe: screen.list.selected], within: rect, leastListRows: Self.leastListRows) : 0
        let height = max(1, rect.maxY - top - paneRows - 1)
        drawList(folding, into: s, rect: Rect(x: rect.x, y: top, w: rect.w, h: height))
        if screen.showsDetail, let row = shown[safe: screen.list.selected] {
            // The last row is for the message.
            let y = top + height + 1
            let area = Rect(x: rect.x, y: y, w: rect.w, h: max(0, rect.maxY - 1 - y))
            pane.draw(row, into: s, rect: area, theme: theme)
        }
        screen.notice.draw(into: s, rect: rect, theme: theme)
    }

    /// The last column is for the scroll hint.
    private func drawList(_ folding: TypeRowFolding, into s: Surface, rect: Rect) {
        let shown = folding.rows
        for (row, index) in screen.list.window(count: shown.count, visible: rect.h).enumerated() {
            TypeBrowserRow(
                row: shown[index],
                fold: folding.spans[shown[index].code],
                isSelected: index == screen.list.selected,
                russian: screen.russian,
                isLeftOut: document.isDeliberatelyUnstyled(screen.kind, shown[index].code),
                theme: theme
            ).draw(into: s, rect: Rect(x: rect.x, y: rect.y + row, w: rect.w - 1, h: 1))
        }
        Widgets.scrollHint(
            s,
            rect: rect,
            offset: screen.list.offset,
            count: shown.count,
            visible: rect.h,
            theme: theme
        )
    }

    private func drawHeader(shown: Int, into s: Surface, rect: Rect) {
        var x = rect.x
        for kind in MapElementKind.allCases {
            let style =
                kind == screen.kind
                ? Style(fg: theme.selectionFg, bg: theme.raisedBg, bold: true) : Style(fg: theme.faint, bg: theme.appBg)
            x = s.text(x, rect.y, " \(kind.plural) ", style) + 1
        }
        s.textRight(rect.maxX, rect.y, summary, Style(fg: theme.dim, bg: theme.appBg))

        screen.search.draw(
            into: s,
            rect: Rect(x: rect.x, y: rect.y + 1, w: rect.w, h: 1),
            trailing: t("%d of %d", shown, screen.rows.count),
            trailingStyle: Style(fg: theme.faint, bg: theme.appBg),
            theme: theme
        )
        s.hline(rect.x, rect.y + 2, rect.w, Glyph.h, Style(fg: theme.rule, bg: theme.appBg))
    }
}
