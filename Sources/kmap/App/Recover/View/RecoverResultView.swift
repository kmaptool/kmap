import Foundation

/// The number of the recovered codes, and the list of the others.
struct RecoverResultView {
    private static let codeColumn = 12
    private static let reasonWidth = 12...24

    let report: RecoveryReport
    let theme: Theme

    /// The worst first, then the most frequent, by kind and by type.
    static func leftAlone(_ outcomes: [CodeOutcome]) -> [CodeOutcome] {
        func rank(_ status: CodeStatus) -> Int? {
            switch status {
            case .mixed: 0
            case .noRule: 1
            case .singleWitness: 2
            default: nil
            }
        }
        return outcomes.compactMap { outcome in rank(outcome.status).map { (rank: $0, outcome: outcome) } }
            .sorted { a, b in
                (a.rank, b.outcome.witnesses, a.outcome.kind.rawValue, a.outcome.type)
                    < (b.rank, a.outcome.witnesses, b.outcome.kind.rawValue, b.outcome.type)
            }
            .map(\.outcome)
    }

    func draw(into s: Surface, rect: Rect, _ notice: Notice) {
        let outcomes = Array(report.outcomes.values)
        let understood = tn("%d understood", outcomes.count { $0.status == .resolved })
        let total = tn("%d code(s) in this map", outcomes.count) + " · " + understood
        var y = Paragraph.draw(total, theme.strong, into: s, rect: rect, y: rect.y, theme: theme) + 1
        if report.style.isEmpty {
            let nothing = t("Nothing to save: this map carries no look to take.")
            y = Paragraph.draw(nothing, theme.text, into: s, rect: rect, y: y, theme: theme)
        }
        let rest = Self.leftAlone(outcomes)
        if !rest.isEmpty {
            let caption = tn(
                "%d code(s) left alone — no rule of ours is aimed at them, so the map goes on drawing them as it did:",
                rest.count
            )
            y = Paragraph.draw(caption, theme.text, into: s, rect: rect, y: y, theme: theme)
            let shown = rest.prefix(max(0, rect.maxY - y - 3))
            for outcome in shown {
                draw(outcome, into: s, rect: Rect(x: rect.x, y: y, w: rect.w, h: 1))
                y += 1
            }
            if shown.count < rest.count, y < rect.maxY {
                let more = tn("and %d more", rest.count - shown.count)
                s.text(rect.x + 2, y, more, Style(fg: theme.dim, bg: theme.appBg))
                y += 1
            }
            y += 1
        }
        guard rect.h > 0 else { return }
        notice.draw(into: s, rect: Rect(x: rect.x, y: min(y, rect.maxY - 1), w: rect.w, h: 1), theme: theme)
    }

    private func draw(_ outcome: CodeOutcome, into s: Surface, rect: Rect) {
        let widths = Self.reasonWidth
        let width = min(widths.upperBound, max(widths.lowerBound, (rect.w - Self.codeColumn) / 3))
        let faint = Style(fg: theme.faint, bg: theme.appBg)
        let code = String(format: "%@ 0x%04x", String(outcome.kind.rawValue), outcome.type)
        s.text(rect.x + 2, rect.y, code, Style(fg: theme.dim, bg: theme.appBg))
        let x = rect.x + Self.codeColumn
        s.text(x, rect.y, reason(outcome.status), faint, limit: width - 1)
        let meaning = outcome.meaning.isEmpty ? t("nothing identified") : outcome.meaning
        s.text(x + width, rect.y, truncate(meaning, to: max(0, rect.maxX - x - width)), faint)
    }

    private func reason(_ status: CodeStatus) -> String {
        switch status {
        case .mixed: t("draws several things")
        case .noRule: t("no rule for it")
        case .singleWitness: t("too few sightings")
        default: ""
        }
    }
}
