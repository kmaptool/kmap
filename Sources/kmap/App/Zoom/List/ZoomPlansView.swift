import Foundation

@MainActor
struct ZoomPlansView {
    private static let footerRows = 6

    let screen: ZoomPlansScreen
    let theme: Theme

    func draw(into s: Surface, rect: Rect) {
        let what = t(
            "A device shows the map at several zoom levels. A zoom plan sets "
                + "the level where each kind of feature appears: trails, roads, "
                + "woodland and so on."
        )
        let faint = Style(fg: theme.faint, bg: theme.appBg)
        var top = Paragraph.draw(s, what, x: rect.x, y: rect.y, width: rect.w, style: faint) + 1
        let marks = t("Plans marked · come with kmap and cannot be edited. Copy one, and the copy is yours to change.")
        let dim = Style(fg: theme.dim, bg: theme.appBg)
        top = Paragraph.draw(s, marks, x: rect.x, y: top, width: rect.w, style: dim) + 1

        let height = max(1, rect.maxY - top - Self.footerRows)
        let rows = drawList(into: s, rect: Rect(x: rect.x, y: top, w: rect.w, h: height))
        // Over the last row on a full screen.
        let y = max(rect.y, min(top + rows + 1, rect.maxY - 1))
        drawFooter(into: s, rect: Rect(x: rect.x, y: y, w: rect.w, h: 1))
    }

    /// - Returns: the number of the visible plans.
    private func drawList(into s: Surface, rect: Rect) -> Int {
        let window = screen.list.window(count: screen.plans.count, visible: rect.h)
        for (row, index) in window.enumerated() {
            let plan = screen.plans[index]
            let ladder = LevelsProfile.with(id: plan.levelsID)?.name ?? ""
            let moved = plan.windows.count
            Widgets.row(
                s,
                rect: Rect(x: rect.x, y: rect.y + row, w: rect.w - 1, h: 1),
                y: rect.y + row,
                text: plan.shownName + "   " + ladder,
                trailing: plan.movesAnything ? tn("%d family(ies) moved", moved) : t("as it comes"),
                theme: theme,
                selected: index == screen.list.selected,
                leading: plan.isBuiltin ? "\(Glyph.dot) " : "  "
            )
        }
        Widgets.scrollHint(
            s,
            rect: rect,
            offset: screen.list.offset,
            count: screen.plans.count,
            visible: rect.h,
            theme: theme
        )
        return window.count
    }

    /// The question, the typed name, or the message.
    private func drawFooter(into s: Surface, rect: Rect) {
        if let naming = screen.naming {
            DraftLine.draw(
                s,
                naming.prompt + ": ",
                draft: screen.name.text,
                rect: rect,
                labelStyle: Style(fg: theme.dim, bg: theme.appBg),
                theme: theme
            )
        } else if let plan = screen.deleting?.subject {
            let warn = Style(fg: theme.warn, bg: theme.appBg, bold: true)
            Notice.draw(t("delete %@?", plan.shownName), warn, into: s, rect: rect)
        } else {
            screen.notice.draw(into: s, rect: rect, theme: theme)
        }
    }
}
