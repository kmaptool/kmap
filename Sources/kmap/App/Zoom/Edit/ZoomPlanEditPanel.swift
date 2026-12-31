import Foundation

/// The selected family, and the levels with their scales.
@MainActor
struct ZoomPlanEditPanel {
    let screen: ZoomPlanEditScreen
    let theme: Theme

    func draw(into s: Surface, rect: Rect) {
        s.vline(rect.x - 2, rect.y, rect.h, Glyph.v, Style(fg: theme.rule, bg: theme.appBg))
        var column = SummaryColumn(s: s, rect: rect, theme: theme, y: rect.y)
        if let family = screen.family {
            column.caption(family.name.uppercased())
            column.line(family.note, tone: theme.dim)
            column.gap()
            draw(family, into: &column)
            column.gap()
        }
        column.caption(t("zoom levels"))
        for (rung, bits) in screen.rungs.bits.enumerated() where column.y < rect.maxY {
            let scale = ZoomRungs.scale(bits: bits).map { "  ·  " + $0 } ?? ""
            let style = Style(fg: rung == screen.column ? theme.text : theme.faint, bg: theme.appBg)
            s.text(rect.x, column.y, t("level %d", rung) + scale, style)
            column.y += 1
        }
    }

    private func draw(_ family: ZoomFamily, into column: inout SummaryColumn) {
        guard let survey = screen.survey, let spread = survey.spread(family), let window = screen.window(family)
        else {
            column.line(t("no rule set on disk yet — build once and this fills in"), tone: theme.faint)
            return
        }
        let label = ZoomRungLabel(rungs: survey.rungs)
        let rungs = window.rungs
        column.line(label.startsAt(rung: rungs.upperBound))
        if rungs.lowerBound > 0 { column.line(label.stopsAt(rung: rungs.lowerBound), tone: theme.dim) }
        if screen.plan.window(family) != nil {
            column.line(t("as it comes: %@", label.name(spread.coarsest)), tone: theme.faint)
        }
        column.line(tn("%d rule(s) in the style", spread.rules), tone: theme.faint)
    }
}
