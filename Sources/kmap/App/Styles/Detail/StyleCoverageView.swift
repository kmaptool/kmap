import Foundation

/// The type codes of the rules compared with the sections of the TYP.
struct StyleCoverageView {
    private static let kindWidth = 12
    private static let mostMissing = 8

    let document: StyleDocument
    let theme: Theme

    var rowCount: Int {
        document.rules == nil ? 2 : 1 + MapElementKind.allCases.count + (document.polygonsNeverDrawn.isEmpty ? 0 : 1)
    }

    /// - Returns: the row after, or `top` without room for a row.
    func draw(into s: Surface, rect: Rect, y top: Int) -> Int {
        guard top + 1 < rect.maxY else { return top }
        let rule = Style(fg: theme.rule, bg: theme.appBg)
        s.sectionRule(rect, top, t("coverage"), labelStyle: Style(fg: theme.dim, bg: theme.appBg), ruleStyle: rule)
        var y = top + 1
        guard document.rules != nil else {
            let text = t("the rule set has not been unpacked yet — run a build once")
            s.text(rect.x, y, text, Style(fg: theme.warn, bg: theme.appBg))
            return y + 1
        }
        for kind in MapElementKind.allCases where y < rect.maxY {
            draw(kind, into: s, rect: Rect(x: rect.x, y: y, w: rect.w, h: 1))
            y += 1
        }
        let missing = document.polygonsNeverDrawn.prefix(Self.mostMissing).map(TypeMeaning.hex)
        guard !missing.isEmpty, y < rect.maxY else { return y }
        let text = t("polygons missing from the draw order, never drawn: %@", missing.joined(separator: " "))
        s.text(rect.x, y, text, Style(fg: theme.danger, bg: theme.appBg))
        return y + 1
    }

    private func draw(_ kind: MapElementKind, into s: Surface, rect: Rect) {
        let coverage = document.coverage(kind)
        let text = Style(fg: theme.text, bg: theme.appBg)
        let faint = Style(fg: theme.faint, bg: theme.appBg)
        s.text(rect.x, rect.y, kind.plural, text)
        let styled = t("%d of %d styled", coverage.both, coverage.emitted)
        var x = s.text(rect.x + Self.kindWidth, rect.y, styled, text, limit: max(0, rect.w - Self.kindWidth))
        if !coverage.unstyled.isEmpty {
            let count = tn("%d fall back to the device", coverage.unstyled.count)
            x = s.text(x + 2, rect.y, count, Style(fg: theme.warn, bg: theme.appBg), limit: max(0, rect.maxX - x - 2))
        }
        if !coverage.deliberate.isEmpty {
            let left = tn("%d left to it on purpose", coverage.deliberate.count)
            x = s.text(x + 2, rect.y, left, faint, limit: max(0, rect.maxX - x - 2))
        }
        if !coverage.unused.isEmpty {
            let unused = tn("%d styled but never emitted", coverage.unused.count)
            let room = max(0, rect.maxX - x - 2)
            s.textRight(rect.maxX, rect.y, truncate(unused, to: room), faint)
        }
    }
}
