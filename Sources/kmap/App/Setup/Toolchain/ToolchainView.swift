import Foundation

@MainActor
struct ToolchainView {
    private static let rowHeight = 3
    private static let detailColumn = 22
    private static let leastNoteRoom = 8

    let screen: ToolchainScreen

    private var installs: ToolchainInstalls { screen.installs }

    func render(into s: Surface, rect: Rect, ctx: AppContext) {
        let theme = ctx.theme
        var y = s.paragraph(
            t("A map needs Java and mkgmap. Everything kmap installs lives under %@.", PathText.display(Paths.root)),
            x: rect.x,
            y: rect.y,
            width: rect.w,
            style: Style(fg: theme.faint, bg: theme.appBg)
        )
        y += 1

        let tools = ctx.tools
        if tools.isEmpty {
            s.text(
                rect.x,
                y,
                t("checking %@", String(Widgets.spinner(ctx.frame))),
                Style(fg: theme.dim, bg: theme.appBg)
            )
            return
        }
        // Whole: a question that is cut off still takes the key.
        let message = installs.message.map { wrapText($0, width: max(1, rect.w - 2)) } ?? []
        let visible = max(1, (rect.maxY - y - message.count) / Self.rowHeight)
        let detailX = max(Self.detailColumn, 4 + (tools.map { Text.cellWidth($0.name) }.max() ?? 0) + 2)
        for i in screen.list.window(count: tools.count, visible: visible) {
            guard y + 2 < rect.maxY - message.count else { break }
            draw(tools[i], into: s, rect: rect, y: y, selected: i == screen.list.selected, detailX: detailX, ctx: ctx)
            y += Self.rowHeight
        }

        for line in message where y < rect.maxY {
            s.text(rect.x + 2, y, line, Style(fg: theme.warn, bg: theme.appBg))
            y += 1
        }

        let lines = installs.log.snapshot()
        guard !lines.isEmpty, y + 2 < rect.maxY else { return }
        y += 1
        s.sectionRule(
            rect,
            y,
            t("log"),
            labelStyle: Style(fg: theme.dim, bg: theme.appBg),
            ruleStyle: Style(fg: theme.rule, bg: theme.appBg)
        )
        y += 1
        Widgets.logPane(
            s,
            rect: Rect(x: rect.x, y: y, w: rect.w, h: max(0, rect.maxY - y)),
            lines: lines,
            theme: theme
        )
    }

    private func draw(
        _ tool: ToolStatus,
        into s: Surface,
        rect: Rect,
        y: Int,
        selected: Bool,
        detailX: Int,
        ctx: AppContext
    ) {
        let theme = ctx.theme
        let bg = selected ? theme.selectionBg : theme.appBg
        let job = installs.queue.running[tool.id]
        let waiting = installs.queue.isWaiting(tool.id)

        if selected {
            s.fill(Rect(x: rect.x, y: y, w: rect.w, h: Self.rowHeight), Style(fg: theme.text, bg: bg))
            s.vline(rect.x, y, Self.rowHeight, Glyph.bar, Style(fg: theme.accent, bg: bg))
        }

        let (marker, tone): (String, Color) = {
            if job != nil { return (String(Widgets.spinner(ctx.frame)), theme.accent) }
            if waiting { return (String(Glyph.dot), theme.dim) }
            return tool.isReady ? (String(Glyph.check), theme.ok) : (String(Glyph.cross), theme.warn)
        }()
        s.text(rect.x + 2, y, marker, Style(fg: tone, bg: bg))
        s.text(rect.x + 4, y, tool.name, Style(fg: theme.strong, bg: bg, bold: true))
        s.text(
            rect.x + detailX,
            y,
            tool.detail,
            Style(fg: theme.faint(on: bg), bg: bg),
            limit: max(0, rect.w - detailX - 2)
        )

        if let job {
            InstallProgressRow.draw(
                s,
                x: rect.x + 4,
                y: y + 1,
                width: rect.w - 6,
                progress: job.progress,
                theme: theme,
                bg: bg
            )
            return
        }

        let status =
            waiting
            ? installs.waitingNote(for: tool.id, ctx)
            : tool.isReady
                ? tool.version ?? t("ready") : tool.isUnused ? t("installed, not used") : t("not installed")
        let after = s.text(
            rect.x + 4,
            y + 1,
            truncate(status, to: rect.w - 6),
            Style(fg: tool.isReady ? theme.dim : theme.warn, bg: bg)
        )
        let room = rect.maxX - after - 4
        if !waiting, let news = ctx.packs.news[tool.id] {
            let text = t("newer one published %@ — press u", news.describedShortly)
            if room > Self.leastNoteRoom {
                s.text(after + 1, y + 1, truncate("\(Glyph.dot) \(text)", to: room), Style(fg: theme.accent, bg: bg))
            }
        } else if tool.isReady, let note = tool.note, room > Self.leastNoteRoom {
            s.text(after + 1, y + 1, truncate("\(Glyph.dot) \(note)", to: room), Style(fg: theme.warn, bg: bg))
        }

        if let third = tool.path ?? tool.note {
            s.text(rect.x + 4, y + 2, truncate(third, to: rect.w - 6), Style(fg: theme.faint(on: bg), bg: bg))
        }
    }
}
