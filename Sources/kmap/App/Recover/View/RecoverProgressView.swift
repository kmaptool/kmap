import Foundation

/// The running stage, with the log under it.
@MainActor
struct RecoverProgressView {
    private static let titleWidth = 45
    private static let leastWidthForBars = 50
    private static let barWidth = 10...28
    private static let downloadBarWidth = 46

    let run: RecoverSession
    let theme: Theme
    let frame: Int

    private var dim: Style { Style(fg: theme.dim, bg: theme.appBg) }

    func draw(into s: Surface, rect: Rect) {
        let isDownload = run.phase == .downloading
        let spinner = String(Widgets.spinner(frame))
        let headline = isDownload ? t("downloading %@", spinner) : t("recovering %@", spinner)
        s.text(rect.x, rect.y, headline, Style(fg: theme.accent, bg: theme.appBg, bold: true))
        s.textRight(rect.maxX, rect.y, Fmt.duration(Date().timeIntervalSince(run.startedAt)), dim)

        let body = Rect(x: rect.x, y: rect.y + 2, w: rect.w, h: rect.h - 2)
        let top = (isDownload ? drawDownload(into: s, rect: body) : drawStages(into: s, rect: body)) + 1
        let lines = run.log.snapshot().suffix(max(0, rect.maxY - top - 1))
        for (row, line) in lines.enumerated() {
            s.text(rect.x, top + row, truncate(line.text, to: rect.w), Style(fg: theme.faint, bg: theme.appBg))
        }
    }

    /// - Returns: the row after.
    private func drawStages(into s: Surface, rect: Rect) -> Int {
        let progress = run.progress.snapshot
        var y = rect.y
        for stage in RecoverStageRow.all(at: progress.stage) where y < rect.maxY - 2 {
            let isRunning = stage.mark == .running
            let (mark, tone) = sign(of: stage.mark)
            s.text(rect.x, y, mark, Style(fg: tone, bg: theme.appBg))
            let title = Style(
                fg: stage.mark == .pending ? theme.faint : theme.text,
                bg: theme.appBg,
                bold: isRunning
            )
            s.text(rect.x + 2, y, truncate(stage.title, to: Self.titleWidth), title)
            if isRunning { drawDetail(progress, into: s, x: rect.x + Self.titleWidth + 4, y: y, rect: rect) }
            y += 1
        }
        return y
    }

    private func sign(of mark: RecoverStageMark) -> (String, Color) {
        switch mark {
        case .done: (String(Glyph.check), theme.ok)
        case .running: (String(Widgets.spinner(frame)), theme.accent)
        case .pending: ("·", theme.faint)
        }
    }

    private func drawDetail(_ progress: RecoverSnapshot, into s: Surface, x: Int, y: Int, rect: Rect) {
        if let fraction = progress.fraction, rect.w > Self.leastWidthForBars {
            let width = min(Self.barWidth.upperBound, max(Self.barWidth.lowerBound, rect.maxX - x - 2))
            Widgets.progressBar(s, x: x, y: y, width: width, fraction: fraction, theme: theme)
        } else if progress.done > 0 {
            s.text(x, y, tn("%d element(s)", progress.done), dim)
        }
    }

    /// - Returns: the row after.
    private func drawDownload(into s: Surface, rect: Rect) -> Int {
        var y = rect.y
        if !run.fetching.isEmpty {
            s.text(rect.x, y, truncate(run.fetching, to: rect.w), Style(fg: theme.text, bg: theme.appBg))
            y += 1
        }
        guard let progress = run.downloader?.progress else { return y }
        let width = min(Self.downloadBarWidth, rect.w)
        Widgets.progressBar(s, x: rect.x, y: y, width: width, fraction: progress.fraction, theme: theme)
        y += 1
        guard progress.total > 0 else { return y }
        s.text(rect.x, y, "\(Fmt.bytes(progress.received)) / \(Fmt.bytes(progress.total))", dim)
        return y + 1
    }
}
