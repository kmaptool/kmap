import Foundation

@MainActor
struct ReassignView {
    let screen: ReassignScreen
    let theme: Theme

    private var faint: Style { Style(fg: theme.faint, bg: theme.appBg) }

    func draw(into s: Surface, rect: Rect) {
        switch screen.stage {
        case .source: drawSources(into: s, rect: rect)
        case .rule: drawRules(into: s, rect: rect)
        case .target: ReassignTargetView(screen: screen, theme: theme).draw(into: s, rect: rect)
        }
        screen.notice.draw(into: s, rect: rect, theme: theme)
    }

    private func drawSources(into s: Surface, rect: Rect) {
        let what = t(
            "%@ is free. Pick the feature to bind to it — its rule moves here and takes effect on the next build.",
            TypeMeaning.hex(screen.freeCode ?? screen.code)
        )
        let top = Paragraph.draw(s, what, x: rect.x, y: rect.y, width: rect.w, style: faint) + 1
        let sources = screen.sources
        let y = screen.filter.drawHeader(
            into: s,
            trailing: tn("%d feature(s)", sources.count),
            trailingStyle: faint,
            rect: rect,
            y: top,
            theme: theme
        )
        guard !sources.isEmpty else {
            s.text(rect.x, y, t("nothing matches"), faint)
            return
        }
        let window = screen.filter.list.window(count: sources.count, visible: max(1, rect.maxY - y - 1))
        for (row, index) in window.enumerated() {
            let source = sources[index]
            Widgets.row(
                s,
                rect: Rect(x: rect.x, y: y + row, w: rect.w, h: 1),
                y: y + row,
                text: "\(source.hex)  \(source.name(preferringRussian: true))",
                trailing: truncate(source.tags.joined(separator: ", "), to: rect.w / 2),
                theme: theme,
                selected: index == screen.filter.list.selected
            )
        }
    }

    private func drawRules(into s: Surface, rect: Rect) {
        let what = t(
            "Moving a rule changes which Garmin type the thing gets — the "
                + "map, not the drawing. It takes effect on the next build, "
                + "and undoing it puts the rule back where mkgmap had it."
        )
        var y = Paragraph.draw(s, what, x: rect.x, y: rect.y, width: rect.w, style: faint) + 1
        let rules = screen.rules, hasRules = screen.document.rules != nil
        if hasRules {
            let count = tn("%2$@ is emitted by %1$d rule(s):", rules.count, TypeMeaning.hex(screen.code))
            s.text(rect.x, y, count, Style(fg: theme.text, bg: theme.appBg))
            y += 1
        }
        guard !rules.isEmpty else {
            let why =
                hasRules
                ? t("no rule in this style emits it — nothing to move")
                : t("the rule set is not unpacked yet — build a map once, then come back")
            let warn = Style(fg: theme.warn, bg: theme.appBg)
            Paragraph.draw(s, why, x: rect.x, y: y, width: rect.w, style: warn, maxY: rect.maxY)
            return
        }
        let window = screen.filter.list.window(count: rules.count, visible: max(1, rect.maxY - y - 1))
        for index in window where y < rect.maxY - 1 {
            Widgets.row(
                s,
                rect: Rect(x: rect.x, y: y, w: rect.w, h: 1),
                y: y,
                text: rules[index].condition,
                trailing: rules[index].tail,
                theme: theme,
                selected: index == screen.filter.list.selected
            )
            y += 1
        }
    }
}
