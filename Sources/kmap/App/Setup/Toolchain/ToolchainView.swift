import Foundation

@MainActor
struct ToolchainView {
    private static let detailColumn = 22

    let screen: ToolchainScreen
    let ctx: AppContext

    private var theme: Theme { ctx.theme }

    func draw(into s: Surface, rect: Rect) {
        let what = t(
            "A map needs Java and mkgmap. Everything kmap installs lives under %@.",
            PathText.display(Paths.root)
        )
        let faint = Style(fg: theme.faint, bg: theme.appBg)
        let top = Paragraph.draw(s, what, x: rect.x, y: rect.y, width: rect.w, style: faint) + 1
        let tools = ctx.tools.list
        if tools.isEmpty {
            let text = t("checking %@", String(Widgets.spinner(ctx.frame)))
            s.text(rect.x, top, text, Style(fg: theme.dim, bg: theme.appBg))
            return
        }

        // In full, as a question may be at the end.
        let message = screen.installs.message.map { wrapText($0, width: max(1, rect.w - 2)) } ?? []
        var y = draw(tools, into: s, rect: Rect(x: rect.x, y: top, w: rect.w, h: rect.maxY - top - message.count))
        for line in message where y < rect.maxY {
            s.text(rect.x + 2, y, line, Style(fg: theme.warn, bg: theme.appBg))
            y += 1
        }
        drawLog(into: s, rect: Rect(x: rect.x, y: y + 1, w: rect.w, h: rect.maxY - y - 1))
    }

    /// - Returns: the row after.
    private func draw(_ tools: [ToolStatus], into s: Surface, rect: Rect) -> Int {
        let widest = tools.map { Text.cellWidth($0.name) }.max() ?? 0
        let detailX = rect.x + max(Self.detailColumn, ToolRow.nameColumn + widest + 2)
        var y = rect.y
        for index in screen.list.window(count: tools.count, visible: max(1, rect.h / ToolRow.height))
        where y + ToolRow.height <= rect.maxY {
            let row = ToolRow(
                tool: tools[index],
                queue: screen.installs.queue,
                isSelected: index == screen.list.selected,
                ctx: ctx
            )
            row.draw(into: s, rect: Rect(x: rect.x, y: y, w: rect.w, h: ToolRow.height), detailX: detailX)
            y += ToolRow.height
        }
        return y
    }

    private func drawLog(into s: Surface, rect: Rect) {
        let lines = screen.installs.log.snapshot()
        guard !lines.isEmpty, rect.h > 1 else { return }
        s.sectionRule(
            rect,
            rect.y,
            t("log"),
            labelStyle: Style(fg: theme.dim, bg: theme.appBg),
            ruleStyle: Style(fg: theme.rule, bg: theme.appBg)
        )
        let pane = Rect(x: rect.x, y: rect.y + 1, w: rect.w, h: rect.h - 1)
        Widgets.logPane(s, rect: pane, lines: lines, theme: theme)
    }
}
