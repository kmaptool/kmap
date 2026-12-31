import Foundation

@MainActor
struct BuildView {
    let screen: BuildScreen
    let theme: Theme
    let frame: Int

    func draw(_ snapshot: BuildSnapshot, into s: Surface, rect: Rect) {
        drawTotal(snapshot, into: s, rect: rect)
        var y = BuildStagesView(stages: snapshot.stages, theme: theme, frame: frame).draw(
            into: s,
            rect: rect,
            y: rect.y + 3
        )
        y += 1
        if let failure = snapshot.failure {
            let danger = Style(fg: theme.danger, bg: theme.appBg)
            y = Paragraph.draw(s, failure, x: rect.x, y: y, width: rect.w, style: danger, maxY: rect.maxY) + 1
        } else if snapshot.finished, !snapshot.outputs.isEmpty {
            y = BuildOutputsView(outputs: snapshot.outputs, theme: theme).draw(into: s, rect: rect, y: y)
        }
        drawLog(into: s, rect: Rect(x: rect.x, y: y, w: rect.w, h: rect.maxY - y))
    }

    private func drawTotal(_ snapshot: BuildSnapshot, into s: Surface, rect: Rect) {
        let (headline, tone) = headline(of: snapshot)
        s.text(rect.x, rect.y, headline, Style(fg: tone, bg: theme.appBg, bold: true))
        let time = (snapshot.finishedAt ?? Date()).timeIntervalSince(snapshot.startedAt)
        s.textRight(rect.maxX, rect.y, Fmt.duration(time), Style(fg: theme.dim, bg: theme.appBg))
        Widgets.progressBar(
            s,
            x: rect.x,
            y: rect.y + 1,
            width: rect.w,
            fraction: snapshot.overall,
            theme: theme,
            fillColor: tone
        )
    }

    private func headline(of snapshot: BuildSnapshot) -> (String, Color) {
        if snapshot.failure != nil { return (t("failed"), theme.danger) }
        if snapshot.cancelled { return (t("cancelled"), theme.warn) }
        if snapshot.finished { return (t("done"), theme.ok) }
        return (t("building %@", String(Widgets.spinner(frame))), theme.accent)
    }

    private func drawLog(into s: Surface, rect: Rect) {
        guard rect.h > 1 else { return }
        let pane = Rect(x: rect.x, y: rect.y + 1, w: rect.w, h: rect.h - 1)
        let lines = screen.log.lines(of: screen.pipeline.log, height: pane.h)
        let scroll = screen.log.scroll
        s.sectionRule(
            rect,
            rect.y,
            scroll > 0 ? t("log") + " · " + t("scrolled back %d", scroll) : t("log"),
            labelStyle: Style(fg: theme.dim, bg: theme.appBg),
            ruleStyle: Style(fg: theme.rule, bg: theme.appBg)
        )
        Widgets.logPane(s, rect: pane, lines: lines, theme: theme, scrollOffset: scroll)
    }
}
