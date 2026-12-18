import Foundation

@MainActor
struct SetupView {
    private static let detailColumn = 20

    let missing: [ToolStatus]
    let installs: SetupInstalls

    func render(into s: Surface, rect: Rect, ctx: AppContext) {
        let theme = ctx.theme
        let faint = Style(fg: theme.faint, bg: theme.appBg)
        var y = s.paragraph(SetupScreen.explanation, x: rect.x, y: rect.y, width: rect.w, style: faint) + 1
        drawTools(into: s, rect: rect, y: &y, ctx: ctx)
        drawStage(into: s, rect: rect, y: &y, ctx: ctx)
        drawLog(into: s, rect: rect, y: y, theme: theme)
    }

    private func drawTools(into s: Surface, rect: Rect, y: inout Int, ctx: AppContext) {
        let theme = ctx.theme
        for tool in missing {
            guard y < rect.maxY else { break }
            let isReady = ctx.tools.first { $0.id == tool.id }?.isReady ?? false
            s.text(
                rect.x,
                y,
                "\(isReady ? Glyph.check : Glyph.dot) \(tool.name)",
                Style(fg: isReady ? theme.ok : theme.dim, bg: theme.appBg)
            )
            s.text(
                rect.x + Self.detailColumn,
                y,
                truncate(tool.detail, to: max(0, rect.w - Self.detailColumn)),
                Style(fg: theme.faint, bg: theme.appBg)
            )
            y += 1
        }
        y += 1
    }

    private func drawStage(into s: Surface, rect: Rect, y: inout Int, ctx: AppContext) {
        let theme = ctx.theme
        switch installs.stage {
        case .asking: break
        case .installing: drawProgress(into: s, rect: rect, y: &y, ctx: ctx)
        case .failed(let reason):
            guard y < rect.maxY else { return }
            let style = Style(fg: theme.danger, bg: theme.appBg)
            y = s.paragraph(reason, x: rect.x, y: y, width: rect.w, style: style, maxY: rect.maxY) + 1
        case .ready:
            guard y < rect.maxY else { return }
            s.text(rect.x, y, t("Everything is in place — press ⏎ to build."), Style(fg: theme.ok, bg: theme.appBg))
            y += 2
        }
    }

    private func drawProgress(into s: Surface, rect: Rect, y: inout Int, ctx: AppContext) {
        guard y + 2 < rect.maxY else { return }
        let theme = ctx.theme
        let progress = installs.progress
        let position = progress.position
        var heading = "\(Widgets.spinner(ctx.frame)) \(progress.tool)"
        if position.of > 1 { heading += "  \(position.index)/\(position.of)" }
        s.text(rect.x, y, heading, Style(fg: theme.strong, bg: theme.appBg, bold: true))
        InstallProgressRow.draw(s, x: rect.x, y: y + 1, width: rect.w, progress: progress, theme: theme)
        y += 4
    }

    private func drawLog(into s: Surface, rect: Rect, y: Int, theme: Theme) {
        guard y < rect.maxY - 1 else { return }
        s.sectionRule(
            rect,
            y,
            t("output"),
            labelStyle: Style(fg: theme.dim, bg: theme.appBg),
            ruleStyle: Style(fg: theme.rule, bg: theme.appBg)
        )
        Widgets.logPane(
            s,
            rect: Rect(x: rect.x, y: y + 1, w: rect.w, h: max(0, rect.maxY - y - 1)),
            lines: installs.log.snapshot().filter { $0.severity > .debug },
            theme: theme
        )
    }
}
