import Foundation

/// The state of the machine and the help of the selected entry.
@MainActor
struct MainMenuStatusPanel {
    private static let labelWidth = 14

    let selected: MainMenuItem?
    let ctx: AppContext

    private var theme: Theme { ctx.theme }
    private var spinner: String { String(Widgets.spinner(ctx.frame)) }

    func draw(into s: Surface, rect: Rect) {
        var column = SummaryColumn(s: s, rect: rect, theme: theme, y: rect.y)
        column.caption(t("state"))
        drawRegions(into: &column)
        drawTools(into: &column)
        drawFiles(into: &column)
        column.gap()
        guard column.y < rect.maxY - 1, let selected else { return }
        column.caption(selected.label.lowercased())
        column.line(selected.about, tone: theme.faint)
    }

    private func drawRegions(into column: inout SummaryColumn) {
        let count = ctx.regions.index.regions.count
        switch ctx.regions.state {
        case .failed(let message): line(t("regions"), message, tone: theme.danger, into: &column)
        case .idle, .loading, .ready:
            // Regions may be in use before the load ends.
            guard count > 0 else {
                line(t("regions"), t("loading %@", spinner), tone: theme.dim, into: &column)
                return
            }
            line(t("regions"), t("%d available", count), tone: theme.ok, into: &column)
        }
    }

    private func drawTools(into column: inout SummaryColumn) {
        guard ctx.tools.isKnown else {
            line(t("toolchain"), t("checking %@", spinner), tone: theme.dim, into: &column)
            return
        }
        let tools = ctx.tools.list, missing = tools.filter { !$0.isReady }
        line(
            t("toolchain"),
            t("%d/%d ready", tools.count - missing.count, tools.count),
            tone: missing.isEmpty ? theme.ok : theme.warn,
            into: &column
        )
        for tool in missing {
            line("", "\(Glyph.cross) " + t("%@ missing", tool.name), tone: theme.warn, into: &column)
        }
    }

    private func drawFiles(into column: inout SummaryColumn) {
        if let file = ctx.settings.damaged {
            line(t("settings"), t("file damaged"), tone: theme.warn, into: &column)
            line("", file.lastPathComponent, tone: theme.dim, into: &column)
        }
        line(t("output"), PathText.display(ctx.settings.settings.outputURL), into: &column)
        let overview = ctx.storage.overview
        let cached = tn("%d extract(s)", overview.cachedExtracts) + " · \(Fmt.bytes(overview.cachedBytes))"
        line(t("cache"), overview.cachedAny ? cached : t("empty"), into: &column)
        line(t("built maps"), overview.builtMaps == 0 ? t("none yet") : "\(overview.builtMaps)", into: &column)
    }

    private func line(_ label: String, _ value: String, tone: Color? = nil, into column: inout SummaryColumn) {
        let s = column.s, rect = column.rect
        guard column.y < rect.maxY else { return }
        s.text(rect.x, column.y, label, Style(fg: theme.faint, bg: theme.appBg), limit: Self.labelWidth)
        s.text(
            rect.x + Self.labelWidth,
            column.y,
            truncate(value, to: max(0, rect.w - Self.labelWidth)),
            Style(fg: tone ?? theme.text, bg: theme.appBg)
        )
        column.y += 1
    }
}
