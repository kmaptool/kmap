import Foundation

struct ProfileEditPanel {
    let name: String
    let levels: LevelsProfile
    let theme: Theme

    func draw(into s: Surface, rect: Rect) {
        s.vline(rect.x - 2, rect.y, rect.h, Glyph.v, Style(fg: theme.rule, bg: theme.appBg))
        var column = SummaryColumn(s: s, rect: rect, theme: theme, y: rect.y)
        column.caption(t("profile"))
        column.line(name)
        column.line(t("selected on the New map screen; fills in every field of the form"), tone: theme.faint)
        column.gap()

        column.caption(t("what it does not include"))
        let left = t(
            "The region, the family id and the output folder. The region and the"
                + " family id are set per map — the device hides maps that share a family id."
                + " The folder is set once, in Settings."
        )
        column.line(left, tone: theme.faint)
        column.gap()

        column.caption(t("changing it later"))
        let later = t(
            "A profile is edited on this page only. Changes made on the New map"
                + " screen apply to one map and do not touch the profile."
        )
        column.line(later, tone: theme.faint)
        column.gap()

        column.caption(t("zoom"))
        column.line(levels.name)
        column.line(levels.note, tone: theme.faint)
    }
}
