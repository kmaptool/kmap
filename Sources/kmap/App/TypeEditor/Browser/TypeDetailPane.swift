import Foundation

/// The pane under the type list: the look of a type and its rules.
struct TypeDetailPane {
    private static let leastPaneRows = 4

    let document: StyleDocument
    let kind: MapElementKind

    /// The rows needed for `row`. A picture wider than the pane is reduced and needs fewer.
    func rows(for row: StyleTypeRow?, within rect: Rect, leastListRows: Int) -> Int {
        // The rule above the pane, and the code with its labels.
        var wanted = 2
        if let section = row?.section, let detail = TypePictureDetail(section) {
            wanted += Widgets.pictureFit(detail.picture, maxColumns: detail.columns(in: rect)).rows + 1
        } else {
            // A row of colours, and the sample of a line.
            wanted += row?.section?.kind == .line ? 4 : 2
        }
        wanted += max(1, row?.meaning?.conditions.count ?? 1)
        return max(Self.leastPaneRows, min(wanted, rect.h - 3 - leastListRows))
    }

    func draw(_ row: StyleTypeRow, into s: Surface, rect: Rect, theme: Theme) {
        guard rect.h > 2 else { return }
        s.hline(rect.x, rect.y, rect.w, Glyph.h, Style(fg: theme.rule, bg: theme.appBg))
        drawTitle(of: row, into: s, rect: rect, theme: theme)
        let body = Rect(x: rect.x, y: rect.y + 2, w: rect.w, h: rect.h - 2)
        let y = drawLook(of: row, into: s, rect: body, theme: theme)
        drawRules(of: row, into: s, rect: Rect(x: rect.x, y: y, w: rect.w, h: max(0, rect.maxY - y)), theme: theme)
    }

    private func drawTitle(of row: StyleTypeRow, into s: Surface, rect: Rect, theme: Theme) {
        let y = rect.y + 1
        var x = s.text(rect.x, y, row.hex, Style(fg: theme.strong, bg: theme.appBg, bold: true))
        for label in [row.section?.englishLabel, row.section?.russianLabel].compactMap(\.self) where !label.isEmpty {
            x = s.text(x + 1, y, "· ", Style(fg: theme.faint, bg: theme.appBg))
            x = s.text(x, y, label, Style(fg: theme.text, bg: theme.appBg))
        }
    }

    /// - Returns: the row after.
    private func drawLook(of row: StyleTypeRow, into s: Surface, rect: Rect, theme: Theme) -> Int {
        guard let section = row.section else {
            let text = t("not styled by this TYP — the device draws its own")
            s.text(rect.x, rect.y, text, Style(fg: theme.warn, bg: theme.appBg))
            return rect.y + 1
        }
        if rect.h > 2, let detail = TypePictureDetail(section) { return detail.draw(into: s, rect: rect, theme: theme) }
        return TypeColourDetail(section: section, hasSample: kind == .line).draw(into: s, rect: rect, theme: theme)
    }

    private func drawRules(of row: StyleTypeRow, into s: Surface, rect: Rect, theme: Theme) {
        guard rect.h > 0 else { return }
        if row.tags.isEmpty && row.meaning == nil {
            let text = t("no rule in this style emits this code")
            s.text(rect.x, rect.y, text, Style(fg: theme.warn, bg: theme.appBg))
            return
        }
        for (at, condition) in (row.meaning?.conditions ?? []).prefix(rect.h).enumerated() {
            let y = rect.y + at
            let x = s.text(rect.x, y, "· ", Style(fg: theme.faint, bg: theme.appBg))
            s.text(x, y, truncate(condition, to: max(0, rect.maxX - x)), Style(fg: theme.dim, bg: theme.appBg))
        }
    }
}
