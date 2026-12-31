import Foundation

@MainActor
struct SetupView {
    private static let detailColumn = 20

    let screen: SetupScreen
    let ctx: AppContext

    private var theme: Theme { ctx.theme }

    func draw(into s: Surface, rect: Rect) {
        let faint = Style(fg: theme.faint, bg: theme.appBg)
        let text = SetupScreen.explanation
        var y = Paragraph.draw(s, text, x: rect.x, y: rect.y, width: rect.w, style: faint) + 1
        for tool in screen.missing where y < rect.maxY {
            draw(tool, into: s, rect: Rect(x: rect.x, y: y, w: rect.w, h: 1))
            y += 1
        }
        y = drawStage(into: s, rect: rect, y: y + 1)
        drawLog(into: s, rect: Rect(x: rect.x, y: y, w: rect.w, h: rect.maxY - y))
    }

    private func draw(_ tool: ToolStatus, into s: Surface, rect: Rect) {
        let isReady = ctx.tools.list.first { $0.id == tool.id }?.isReady ?? false
        let name = Style(fg: isReady ? theme.ok : theme.dim, bg: theme.appBg)
        s.text(rect.x, rect.y, "\(isReady ? Glyph.check : Glyph.dot) \(tool.name)", name)
        let detail = truncate(tool.detail, to: max(0, rect.w - Self.detailColumn))
        s.text(rect.x + Self.detailColumn, rect.y, detail, Style(fg: theme.faint, bg: theme.appBg))
    }

    /// - Returns: the row after.
    private func drawStage(into s: Surface, rect: Rect, y: Int) -> Int {
        guard y < rect.maxY else { return y }
        switch screen.installs.stage {
        case .asking: return y
        case .installing: return drawProgress(into: s, rect: rect, y: y)
        case .failed(let reason):
            let danger = Style(fg: theme.danger, bg: theme.appBg)
            return Paragraph.draw(s, reason, x: rect.x, y: y, width: rect.w, style: danger, maxY: rect.maxY) + 1
        case .ready:
            s.text(rect.x, y, t("Everything is in place — press ⏎ to build."), Style(fg: theme.ok, bg: theme.appBg))
            return y + 2
        }
    }

    private func drawProgress(into s: Surface, rect: Rect, y: Int) -> Int {
        guard y + 2 < rect.maxY else { return y }
        let progress = screen.installs.progress
        let (index, count) = progress.position
        let place = count > 1 ? "  \(index)/\(count)" : ""
        let strong = Style(fg: theme.strong, bg: theme.appBg, bold: true)
        s.text(rect.x, y, "\(Widgets.spinner(ctx.frame)) \(progress.tool)\(place)", strong)
        InstallProgressRow.draw(s, x: rect.x, y: y + 1, width: rect.w, progress: progress, theme: theme)
        return y + 4
    }

    private func drawLog(into s: Surface, rect: Rect) {
        guard rect.h > 1 else { return }
        s.sectionRule(
            rect,
            rect.y,
            t("output"),
            labelStyle: Style(fg: theme.dim, bg: theme.appBg),
            ruleStyle: Style(fg: theme.rule, bg: theme.appBg)
        )
        let lines = screen.installs.log.snapshot().filter { $0.severity > .debug }
        let pane = Rect(x: rect.x, y: rect.y + 1, w: rect.w, h: rect.h - 1)
        Widgets.logPane(s, rect: pane, lines: lines, theme: theme)
    }
}
