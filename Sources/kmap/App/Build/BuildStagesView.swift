import Foundation

/// The stages of a build. One that runs beside the others is indented.
struct BuildStagesView {
    private static let detailColumn = 26
    private static let leastWidthForBars = 60
    private static let barWidth = 10...24
    private static let roomAfterBar = 30
    /// For the result and the log.
    private static let rowsBelow = 4

    let stages: [BuildStage]
    let theme: Theme
    let frame: Int

    /// - Returns: the row after.
    @MainActor
    func draw(into s: Surface, rect: Rect, y top: Int) -> Int {
        let titlesEnd = stages.map { indent(of: $0) + 2 + Text.cellWidth($0.id.title) }.max() ?? 0
        let detailX = rect.x + max(Self.detailColumn, titlesEnd + 2)
        var y = top
        for stage in stages where y < rect.maxY - Self.rowsBelow {
            draw(stage, into: s, rect: Rect(x: rect.x, y: y, w: rect.w, h: 1), detailX: detailX)
            y += 1
        }
        return y
    }

    private func indent(of stage: BuildStage) -> Int { stage.id.runsBeside ? 2 : 0 }

    @MainActor
    private func draw(_ stage: BuildStage, into s: Surface, rect: Rect, detailX: Int) {
        // A stage that waits for another is shown as not begun.
        let isHeld = stage.isHeld(among: stages)
        let status = isHeld ? .pending : stage.status
        let isActive = status == .running
        let x = rect.x + indent(of: stage)
        if stage.id.runsBeside { s.put(rect.x, rect.y, Glyph.v, Style(fg: theme.rule, bg: theme.appBg)) }
        let (mark, tone) = mark(of: status)
        s.text(x, rect.y, mark, Style(fg: tone, bg: theme.appBg))
        let isQuiet = status == .pending || status == .skipped
        let title = Style(fg: isQuiet ? theme.faint : theme.text, bg: theme.appBg, bold: isActive)
        s.text(x + 2, rect.y, stage.id.title, title, limit: max(0, detailX - 2 - (x + 2)))

        guard !isHeld else { return }
        var detailX = detailX
        if isActive, let fraction = stage.fraction, rect.w > Self.leastWidthForBars {
            let room = rect.maxX - detailX - Self.roomAfterBar
            let width = min(Self.barWidth.upperBound, max(Self.barWidth.lowerBound, room))
            Widgets.progressBar(s, x: detailX, y: rect.y, width: width, fraction: fraction, theme: theme)
            detailX += width + 2
        }
        let detail = truncate(stage.detail, to: max(0, rect.maxX - detailX))
        s.text(detailX, rect.y, detail, Style(fg: isActive ? theme.dim : theme.faint, bg: theme.appBg))
    }

    @MainActor
    private func mark(of status: StageStatus) -> (String, Color) {
        switch status {
        case .pending: ("·", theme.faint)
        case .running: (String(Widgets.spinner(frame)), theme.accent)
        case .done: (String(Glyph.check), theme.ok)
        case .skipped: ("–", theme.faint)
        case .failed: (String(Glyph.cross), theme.danger)
        }
    }
}
