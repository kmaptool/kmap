import Foundation

@MainActor
struct ToolRow {
    static let height = 3
    static let nameColumn = 4
    private static let leastNoteWidth = 8

    let tool: ToolStatus
    let queue: InstallQueue
    let isSelected: Bool
    let ctx: AppContext

    private var theme: Theme { ctx.theme }

    private var bg: Color { isSelected ? theme.selectionBg : theme.appBg }

    private var isWaiting: Bool { queue.isWaiting(tool.id) }

    private var busy: ToolchainBusy { ToolchainBusy(queue: queue, ctx: ctx) }

    /// The list is older than the change of the tool.
    private var isStale: Bool { ctx.tools.changed.contains(tool.id) }

    private var mark: (String, Color) {
        if queue.running[tool.id] != nil { return (String(Widgets.spinner(ctx.frame)), theme.accent) }
        if isWaiting || isStale { return (String(Glyph.dot), theme.dim) }
        return tool.isReady ? (String(Glyph.check), theme.ok) : (String(Glyph.cross), theme.warn)
    }

    private var state: String {
        if isWaiting || isStale { return busy.reason(for: tool.id) ?? "" }
        if tool.isReady { return tool.version ?? t("ready") }
        return tool.isUnused ? t("installed, not used") : t("not installed")
    }

    /// The available update, or else the note of an installed tool.
    private var note: (String, Color)? {
        if !isWaiting, let news = ctx.packs.news[tool.id] {
            return (t("newer one published %@ — press u", news.describedShortly), theme.accent)
        }
        return tool.isReady ? tool.note.map { ($0, theme.warn) } : nil
    }

    func draw(into s: Surface, rect: Rect, detailX: Int) {
        if isSelected {
            s.fill(rect, Style(fg: theme.text, bg: bg))
            s.vline(rect.x, rect.y, rect.h, Glyph.bar, Style(fg: theme.accent, bg: bg))
        }
        let (mark, tone) = mark
        s.text(rect.x + 2, rect.y, mark, Style(fg: tone, bg: bg))
        let x = rect.x + Self.nameColumn
        s.text(x, rect.y, tool.name, Style(fg: theme.strong, bg: bg, bold: true))
        let faint = Style(fg: theme.faint(on: bg), bg: bg)
        s.text(detailX, rect.y, tool.detail, faint, limit: max(0, rect.maxX - detailX - 2))

        let width = rect.w - Self.nameColumn - 2
        if let job = queue.running[tool.id] {
            InstallProgressRow.draw(s, x: x, y: rect.y + 1, width: width, progress: job.progress, theme: theme, bg: bg)
            return
        }
        let end = s.text(
            x,
            rect.y + 1,
            truncate(state, to: width),
            Style(fg: tool.isReady || isStale ? theme.dim : theme.warn, bg: bg)
        )
        let room = rect.maxX - end - 4
        if let (note, tone) = note, room > Self.leastNoteWidth {
            s.text(end + 1, rect.y + 1, truncate("\(Glyph.dot) \(note)", to: room), Style(fg: tone, bg: bg))
        }
        if let last = tool.path ?? tool.note { s.text(x, rect.y + 2, truncate(last, to: width), faint) }
    }
}
