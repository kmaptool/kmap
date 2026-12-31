import Foundation

/// The list, with the choices of the selected profile under it.
@MainActor
struct ProfilesView {
    /// With the last row, for the message.
    private static let summaryRows = 8

    let screen: ProfilesScreen
    let currentID: String
    let theme: Theme

    func draw(into s: Surface, rect: Rect) {
        let faint = Style(fg: theme.faint, bg: theme.appBg)
        let explanation = t(
            "A profile is a saved set of build settings. Pick one on the New "
                + "map screen and every field fills in from it. Anything changed after "
                + "that applies to the current map only — the profile itself stays as "
                + "it was."
        )
        var top = Paragraph.draw(s, explanation, x: rect.x, y: rect.y, width: rect.w, style: faint) + 1
        let profiles = screen.matching
        if screen.search.showing {
            screen.search.draw(
                into: s,
                rect: Rect(x: rect.x, y: top, w: rect.w, h: 1),
                trailing: t("%d of %d", profiles.count, screen.profiles.count),
                trailingStyle: faint,
                theme: theme
            )
            top += 1
        }
        if profiles.isEmpty {
            s.text(rect.x, top, screen.search.nothingMatches, faint)
        } else {
            drawList(profiles, into: s, rect: Rect(x: rect.x, y: top, w: rect.w, h: rect.maxY - top))
        }
        drawLastRow(into: s, rect: rect)
    }

    private func drawList(_ profiles: [BuildProfile], into s: Surface, rect: Rect) {
        let height = max(1, rect.h - Self.summaryRows)
        let window = screen.list.window(count: profiles.count, visible: height)
        for (row, index) in window.enumerated() {
            let isCurrent = profiles[index].id == currentID
            Widgets.row(
                s,
                rect: Rect(x: rect.x, y: rect.y + row, w: rect.w - 1, h: 1),
                y: rect.y + row,
                text: profiles[index].name,
                trailing: isCurrent ? t("in use") : "",
                theme: theme,
                selected: index == screen.list.selected,
                leading: isCurrent ? "\(Glyph.dot) " : "  "
            )
        }
        Widgets.scrollHint(
            s,
            rect: Rect(x: rect.x, y: rect.y, w: rect.w, h: height),
            offset: screen.list.offset,
            count: profiles.count,
            visible: height,
            theme: theme
        )

        let y = rect.y + window.count + 1
        guard let profile = profiles[safe: screen.list.selected], y + 1 < rect.maxY else { return }
        s.hline(rect.x, y, rect.w, Glyph.h, Style(fg: theme.rule, bg: theme.appBg))
        let lines = ProfileSummary.lines(of: profile.choices, styles: screen.styles ?? [])
        for (row, line) in lines.enumerated() where y + 1 + row < rect.maxY - 1 {
            s.text(rect.x, y + 1 + row, truncate(line, to: rect.w), Style(fg: theme.text, bg: theme.appBg))
        }
    }

    /// The question, the typed name, or the message.
    private func drawLastRow(into s: Surface, rect: Rect) {
        if let profile = screen.deleting?.subject {
            let danger = Style(fg: theme.danger, bg: theme.appBg, bold: true)
            Notice.draw(t("delete %@?  (y/n)", profile.name), danger, into: s, rect: rect)
        } else if let naming = screen.naming {
            DraftLine.draw(
                s,
                naming.prompt + ": ",
                draft: screen.name.text,
                rect: Rect(x: rect.x, y: rect.maxY - 1, w: rect.w, h: 1),
                labelStyle: Style(fg: theme.text, bg: theme.appBg),
                theme: theme
            )
        } else {
            screen.notice.draw(into: s, rect: rect, theme: theme)
        }
    }
}
