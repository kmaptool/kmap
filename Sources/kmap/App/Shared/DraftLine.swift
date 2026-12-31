import Foundation

/// A label and the typed text with the cursor.
enum DraftLine {
    /// For a value in a row: `draft` with the cursor.
    static func value(_ draft: String, width: Int) -> String { tail(draft, width: width - 1) + "▏" }

    /// The end of `draft`, where it is too long.
    static func tail(_ draft: String, width: Int) -> String {
        guard !draft.isEmpty, Text.cellWidth(draft) > width else { return draft }
        var tail = "", room = width - 1
        for character in draft.reversed() {
            room -= Text.cellWidth(String(character))
            guard room >= 0 else { break }
            tail.append(character)
        }
        return "…" + String(tail.reversed())
    }

    /// On the first row of `rect`, which is cleared.
    /// - Returns: the column of the cursor.
    @discardableResult
    static func draw(
        _ s: Surface,
        _ label: String,
        draft: String,
        rect: Rect,
        labelStyle: Style,
        theme: Theme
    ) -> Int {
        s.fill(Rect(x: rect.x, y: rect.y, w: rect.w, h: 1), Style(fg: theme.text, bg: theme.appBg))
        let start = s.text(rect.x, rect.y, label, labelStyle)
        let shown = tail(draft, width: rect.maxX - start - 1)
        let end = s.text(start, rect.y, shown, Style(fg: theme.strong, bg: theme.appBg, bold: true))
        s.put(end, rect.y, "▏", Style(fg: theme.accent, bg: theme.appBg))
        return end
    }
}
