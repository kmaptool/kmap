import Foundation

/// The search over a list. The query stays after the box is closed.
struct SearchBox {
    var query = ""
    /// Whether the box gets the keys.
    var open = false

    var showing: Bool { open || !query.isEmpty }
    /// For the title of the screen.
    var subject: String? { showing ? t("search") : nil }
    var nothingMatches: String { t("nothing matches \"%@\"", query) }

    /// While the box is open.
    var hints: [Hint] {
        [Hint(key: Glyph.enter, label: t("keep")), Hint(key: "esc", label: t("clear"))]
    }

    /// A changed query moves the list to the top.
    mutating func take(_ key: KeyEvent, list: inout ListState) -> Route {
        switch key {
        case .enter: open = false
        case .esc:
            open = false
            query = ""
            list.selected = 0
        case .ctrl("c"): return .quit
        default:
            let old = query
            if query.type(key), query != old { list.selected = 0 }
        }
        return .none
    }

    /// Clears the query on Esc in the list.
    /// - Returns: false without a query.
    mutating func drop(list: inout ListState) -> Bool {
        guard !query.isEmpty else { return false }
        query = ""
        list.selected = 0
        return true
    }

    /// On the first row of `rect`.
    /// - Returns: the column after the box.
    @discardableResult
    func draw(into s: Surface, rect: Rect, theme: Theme) -> Int {
        let label = t("search") + ": ", labelStyle = Style(fg: theme.dim, bg: theme.appBg)
        guard open else {
            let start = s.text(rect.x, rect.y, label, labelStyle)
            let shown = truncate(query, to: max(0, rect.maxX - start))
            return s.text(start, rect.y, shown, Style(fg: theme.strong, bg: theme.appBg, bold: true))
        }
        return DraftLine.draw(s, label, draft: query, rect: rect, labelStyle: labelStyle, theme: theme) + 1
    }

    /// With a note at the right.
    func draw(into s: Surface, rect: Rect, trailing: String, trailingStyle: Style, theme: Theme) {
        let area = Rect(x: rect.x, y: rect.y, w: max(0, rect.w - Text.cellWidth(trailing) - 1), h: 1)
        draw(into: s, rect: area, theme: theme)
        s.textRight(rect.maxX, rect.y, trailing, trailingStyle)
    }
}
