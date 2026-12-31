import Foundation

/// A list with a query. Letters go to the query, so its screen has no commands on letters.
struct TypedFilter {
    var query = ""
    var list = ListState()

    var isEmpty: Bool { query.isEmpty }
    var nothingMatches: String { t("nothing matches \"%@\"", query) }

    /// In any case of letters.
    func matches(_ fields: [String]) -> Bool {
        let q = query.lowercased()
        return fields.contains { $0.lowercased().contains(q) }
    }

    /// - Returns: false for a key of neither the list nor the query.
    mutating func take(_ key: KeyEvent, count: Int) -> Bool {
        if list.navigate(key, count: count, letters: false) { return true }
        let old = query
        guard query.type(key) else { return false }
        if query != old { list.selected = 0 }
        return true
    }

    /// Clears the query on Esc.
    /// - Returns: false without a query.
    mutating func clear() -> Bool {
        guard !query.isEmpty else { return false }
        query = ""
        list.selected = 0
        return true
    }

    mutating func reset() {
        query = ""
        list = ListState()
    }

    /// The query, a note at the right and a rule.
    /// - Returns: the row under the rule.
    func drawHeader(
        into s: Surface,
        trailing: String,
        trailingStyle: Style,
        rect: Rect,
        y: Int,
        theme: Theme
    ) -> Int {
        DraftLine.draw(
            s,
            t("filter") + ": ",
            draft: query,
            rect: Rect(x: rect.x, y: y, w: max(0, rect.w - Text.cellWidth(trailing) - 1), h: 1),
            labelStyle: Style(fg: theme.dim, bg: theme.appBg),
            theme: theme
        )
        s.textRight(rect.maxX, y, trailing, trailingStyle)
        s.hline(rect.x, y + 1, rect.w, Glyph.h, Style(fg: theme.rule, bg: theme.appBg))
        return y + 2
    }
}
