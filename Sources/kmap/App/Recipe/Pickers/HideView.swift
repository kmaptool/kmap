import Foundation

@MainActor
struct HideView {
    private static let nameColumn = 6
    private static let noteColumn = 38

    let screen: HideScreen
    let theme: Theme

    func draw(into s: Surface, rect: Rect) {
        let rows = screen.rows
        let hidden = screen.hidden.count
        let faint = Style(fg: theme.faint, bg: theme.appBg)
        let top = screen.filter.drawHeader(
            into: s,
            trailing: hidden == 0 ? tn("%d feature(s)", HideableFeatures.all.count) : tn("%d hidden", hidden),
            trailingStyle: hidden == 0 ? faint : Style(fg: theme.warn, bg: theme.appBg),
            rect: rect,
            y: rect.y,
            theme: theme
        )
        guard !rows.isEmpty else {
            s.text(rect.x, top, screen.filter.nothingMatches, faint)
            return
        }

        drawRows(rows, into: s, rect: Rect(x: rect.x, y: top, w: rect.w, h: max(1, rect.maxY - top - 1)))
        guard rect.maxY - 1 > top else { return }
        let note = t("kept until you change it · applies to the map and to the custom POI file")
        s.text(rect.x, rect.maxY - 1, note, faint, limit: rect.w)
    }

    private func drawRows(_ rows: [HideRow], into s: Surface, rect: Rect) {
        let rowsRect = Widgets.rowsBeside(scrollBarOf: rect, count: rows.count, visible: rect.h)
        for (row, index) in screen.filter.list.window(count: rows.count, visible: rect.h).enumerated() {
            let y = rect.y + row
            switch rows[index] {
            case .heading(let category):
                s.sectionRule(
                    rowsRect,
                    y,
                    HideableNames.category(category),
                    labelStyle: Style(fg: theme.dim, bg: theme.appBg, bold: true),
                    ruleStyle: Style(fg: theme.rule, bg: theme.appBg)
                )
            case .feature(let feature):
                let area = Rect(x: rowsRect.x, y: y, w: rowsRect.w, h: 1)
                draw(feature, into: s, rect: area, isSelected: index == screen.filter.list.selected)
            }
        }
        Widgets.scrollHint(
            s,
            rect: rect,
            offset: screen.filter.list.offset,
            count: rows.count,
            visible: rect.h,
            theme: theme
        )
    }

    private func draw(_ feature: HideableFeature, into s: Surface, rect: Rect, isSelected: Bool) {
        let isHidden = screen.hidden.contains(feature.id)
        let bg = isSelected ? theme.selectionBg : theme.appBg
        let faint = theme.faint(on: bg)
        s.fill(rect, Style(fg: theme.text, bg: bg))
        let box = Style(fg: isHidden ? theme.warn : faint, bg: bg, bold: isHidden)
        s.text(rect.x + 2, rect.y, isHidden ? "[\(Glyph.check)]" : "[ ]", box)
        s.text(
            rect.x + Self.nameColumn,
            rect.y,
            feature.localizedName,
            Style(fg: isHidden ? theme.warn : theme.text, bg: bg, bold: isSelected),
            limit: Self.noteColumn - Self.nameColumn - 2
        )
        guard !feature.note.isEmpty else { return }
        let x = rect.x + Self.noteColumn
        s.text(x, rect.y, truncate(t(feature.note), to: max(0, rect.maxX - x)), Style(fg: faint, bg: bg))
    }
}
