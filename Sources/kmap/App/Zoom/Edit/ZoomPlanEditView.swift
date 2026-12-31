import Foundation

@MainActor
struct ZoomPlanEditView {
    /// With 1 cell of gap.
    private static let nameWidth = Layout.fieldLabel + 1

    let screen: ZoomPlanEditScreen
    let theme: Theme

    private var explanation: String {
        screen.plan.isBuiltin
            ? t(
                "This plan comes with kmap and cannot be edited. Copy it on the plans "
                    + "page, and the copy is yours to change."
            )
            : t(
                "Choose the zoom levels where each kind of feature is shown. Arrows "
                    + "move the cursor, space turns a level on or off; the range is always "
                    + "continuous."
            )
    }

    func draw(into s: Surface, rect whole: Rect) {
        let (rect, panel) = Layout.split(whole)
        let faint = Style(fg: theme.faint, bg: theme.appBg)
        Paragraph.draw(s, explanation, x: rect.x, y: rect.y, width: rect.w, style: faint)
        var y = ladderRow(in: rect)
        Widgets.field(
            s,
            rect: Rect(x: rect.x, y: y, w: rect.w, h: 1),
            y: y,
            label: t("Zoom levels"),
            value: screen.levels.name,
            theme: theme,
            labelWidth: Self.nameWidth,
            selected: screen.family == nil
        )
        y += 2

        let rungs = screen.rungs
        let gridX = rect.x + Widgets.markerWidth + Self.nameWidth
        let grid = ZoomPlanGrid(x: gridX, width: rect.maxX - gridX, count: rungs.bits.count)
        y += drawHeader(into: s, grid: grid, rungs: rungs, y: y)
        y = drawFamilies(into: s, rect: Rect(x: rect.x, y: y, w: rect.w, h: rect.maxY - 2 - y), grid: grid)

        let noRules = t("no rule set on disk yet — build once and this fills in")
        let note = screen.message ?? (screen.survey?.isEmpty == false ? nil : noRules)
        if let note, y + 1 < rect.maxY {
            let warn = Style(fg: theme.warn, bg: theme.appBg)
            Paragraph.draw(s, note, x: rect.x + 2, y: y + 1, width: rect.w - 2, style: warn, maxY: rect.maxY)
        }
        if let panel { ZoomPlanEditPanel(screen: screen, theme: theme).draw(into: s, rect: panel) }
    }

    /// The open list of the sets of levels.
    func drawPicker(into s: Surface, rect: Rect) {
        guard let picking = screen.picking else { return }
        let form = Layout.split(rect).form
        Widgets.optionList(
            s,
            within: form,
            anchorRow: ladderRow(in: form),
            options: LevelsProfile.all.map(\.name),
            at: picking,
            theme: theme
        )
    }

    private func ladderRow(in rect: Rect) -> Int { rect.y + wrapText(explanation, width: rect.w).count + 1 }

    /// The scale of each level, or its number. Where they are wider than the columns, every other
    /// one is a row lower.
    /// - Returns: the number of the rows.
    private func drawHeader(into s: Surface, grid: ZoomPlanGrid, rungs: ZoomRungs, y: Int) -> Int {
        let heads = rungs.bits.enumerated().map { ZoomRungs.shortScale(bits: $0.element) ?? "\($0.offset)" }
        let rows = heads.contains { Text.cellWidth($0) + 1 > grid.step } ? 2 : 1
        for (rung, head) in heads.enumerated() {
            let isCursor = rung == screen.column
            let style = Style(fg: isCursor ? theme.accent : theme.faint, bg: theme.appBg, bold: isCursor)
            s.text(grid.column(rung), y + rung % rows, head, style)
        }
        return rows
    }

    /// - Returns: the row after.
    private func drawFamilies(into s: Surface, rect: Rect, grid: ZoomPlanGrid) -> Int {
        let families = ZoomFamily.all
        let height = max(1, rect.h)
        let rowsRect = Widgets.rowsBeside(scrollBarOf: rect, count: families.count, visible: height)
        screen.families.selected = max(0, screen.list.selected - 1)
        let window = screen.families.window(count: families.count, visible: height)
        for (row, index) in window.enumerated() {
            let area = Rect(x: rowsRect.x, y: rect.y + row, w: rowsRect.w, h: 1)
            draw(families[index], into: s, rect: area, grid: grid, isSelected: index == screen.list.selected - 1)
        }
        Widgets.scrollHint(
            s,
            rect: Rect(x: rect.x, y: rect.y, w: rect.w, h: height),
            offset: screen.families.offset,
            count: families.count,
            visible: height,
            theme: theme
        )
        return rect.y + window.count
    }

    private func draw(_ family: ZoomFamily, into s: Surface, rect: Rect, grid: ZoomPlanGrid, isSelected: Bool) {
        let bg = isSelected ? theme.selectionBg : theme.appBg
        s.fill(rect, Style(fg: theme.text, bg: bg))
        s.text(rect.x, rect.y, Widgets.marker(isSelected), Style(fg: theme.accent, bg: bg))
        let name = Style(fg: isSelected ? theme.selectionFg : theme.text, bg: bg)
        s.text(rect.x + 2, rect.y, family.name, name, limit: Layout.fieldLabel)
        for rung in 0..<grid.count {
            let isCursor = isSelected && rung == screen.column
            let (mark, tone) = mark(of: rung, family, on: bg)
            let style = Style(fg: isCursor ? theme.strong : tone, bg: isCursor ? theme.raisedBg : bg, bold: isCursor)
            s.text(grid.column(rung), rect.y, mark, style)
        }
    }

    /// On, on in the rules only, or off.
    private func mark(of rung: Int, _ family: ZoomFamily, on bg: Color) -> (String, Color) {
        guard let spread = screen.survey?.spread(family), let window = screen.window(family) else {
            return (" · ", theme.rule(on: bg))
        }
        if window.contains(rung) { return ("███", screen.plan.window(family) == nil ? theme.text : theme.ok) }
        if (spread.finest...spread.coarsest).contains(rung) { return ("░░░", theme.faint(on: bg)) }
        return (" · ", theme.rule(on: bg))
    }
}
