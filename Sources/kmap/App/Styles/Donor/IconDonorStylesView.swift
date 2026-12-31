import Foundation

/// The sources: a picture file and the other styles.
@MainActor
struct IconDonorStylesView {
    let screen: IconDonorScreen
    let theme: Theme

    func draw(into s: Surface, rect: Rect) {
        let faint = Style(fg: theme.faint, bg: theme.appBg)
        let explanation = t(
            "A drawing comes from a picture on disk, or from another "
                + "style whose TYP is readable — a compiled one has nothing to "
                + "offer until it is imported, which decompiles it."
        )
        var y = Paragraph.draw(s, explanation, x: rect.x, y: rect.y, width: rect.w, style: faint) + 1
        Widgets.row(
            s,
            rect: Rect(x: rect.x, y: y, w: rect.w, h: 1),
            y: y,
            text: t("A picture on disk — PNG, JPEG, SVG…"),
            trailing: t("read at %d px", screen.iconSize),
            theme: theme,
            selected: screen.list.selected == 0,
            leading: "＋ ",
            leadingColor: theme.accent
        )
        y += 1

        let styles = screen.styles ?? []
        if styles.isEmpty, y < rect.maxY {
            s.text(rect.x, y, "  " + t("no other readable style — import one to borrow from it"), faint)
            y += 1
        }
        // Between the first row and the message.
        let message = screen.message.map { wrapText($0, width: rect.w) } ?? []
        let bottom = rect.maxY - max(1, message.count)
        y = drawStyles(styles, into: s, rect: Rect(x: rect.x, y: y, w: rect.w, h: bottom - y))
        for (row, line) in message.enumerated() where bottom + row >= y {
            s.text(rect.x, bottom + row, line, Style(fg: theme.warn, bg: theme.appBg))
        }
    }

    /// - Returns: the row after.
    private func drawStyles(_ styles: [MapStyle], into s: Surface, rect: Rect) -> Int {
        var y = rect.y
        let first = max(0, screen.list.selected - max(1, rect.h))
        for (index, style) in styles.enumerated().dropFirst(first) where y < rect.maxY {
            Widgets.row(
                s,
                rect: Rect(x: rect.x, y: y, w: rect.w, h: 1),
                y: y,
                text: style.name,
                trailing: t("family %d", style.familyID),
                theme: theme,
                selected: index + 1 == screen.list.selected
            )
            y += 1
        }
        return y
    }
}
