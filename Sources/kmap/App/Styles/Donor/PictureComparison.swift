import Foundation

/// The current drawing beside the new one.
struct PictureComparison {
    private static let leastRightColumn = 24
    private static let gap = 6

    let current: XpmBlock?
    let incoming: XpmBlock?
    let theme: Theme

    /// - Returns: the row after.
    func draw(into s: Surface, rect: Rect) -> Int {
        let columns = max(2, (rect.w - Self.gap) / 2)
        let rows = max(1, rect.h - 2)
        let right = rightColumn(in: rect)
        let caption = Style(fg: theme.dim, bg: theme.appBg)
        s.text(rect.x, rect.y, t("now"), caption)
        s.text(right, rect.y, t("would become"), caption)
        if current == nil { s.text(rect.x, rect.y + 1, t("nothing"), Style(fg: theme.faint, bg: theme.appBg)) }
        var used = 1
        for (x, picture) in [(rect.x, current), (right, incoming)] {
            guard let picture else { continue }
            let height = Widgets.picture(
                s,
                x: x,
                y: rect.y + 1,
                picture,
                background: theme.appBg,
                maxColumns: columns,
                maxRows: rows
            )
            used = max(used, height)
        }
        return rect.y + 1 + used + 1
    }

    /// The column of the new drawing.
    func rightColumn(in rect: Rect) -> Int {
        let columns = max(2, (rect.w - Self.gap) / 2)
        let rows = max(1, rect.h - 2)
        let width = current.map { Widgets.pictureFit($0, maxColumns: columns, maxRows: rows).columns } ?? 0
        return rect.x + max(Self.leastRightColumn, width + Self.gap)
    }
}
