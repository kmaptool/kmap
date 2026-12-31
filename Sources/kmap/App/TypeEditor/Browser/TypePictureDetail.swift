import Foundation

/// The drawing of a type at the largest scale that fits, with the night one, the size and the
/// colours.
struct TypePictureDetail {
    private static let leastFactsWidth = 12

    let picture: XpmBlock
    let night: XpmBlock?

    /// Nil without a drawing.
    init?(_ section: TypSection) {
        guard let picture = section.picture, !section.patternIsBlank else { return nil }
        self.picture = picture
        night = section.nightPicture
    }

    func columns(in rect: Rect) -> Int { max(2, night == nil ? rect.w / 2 : rect.w / 3) }

    /// - Returns: the row after.
    func draw(into s: Surface, rect: Rect, theme: Theme) -> Int {
        let y = rect.y, rows = max(1, rect.h - 1), columns = columns(in: rect)
        let fit = Widgets.pictureFit(picture, maxColumns: columns, maxRows: rows)
        Widgets.picture(s, x: rect.x, y: y, picture, background: theme.appBg, maxColumns: columns, maxRows: rows)
        var right = rect.x + fit.columns + 2
        if let night, !night.isBlank {
            Widgets.picture(s, x: right, y: y, night, background: theme.appBg, maxColumns: columns, maxRows: rows)
            s.text(right, y + fit.rows, t("night"), Style(fg: theme.faint, bg: theme.appBg))
            s.text(rect.x, y + fit.rows, t("day"), Style(fg: theme.faint, bg: theme.appBg))
            right += Widgets.pictureFit(night, maxColumns: columns, maxRows: rows).columns + 2
        }
        let facts = Rect(x: right, y: y, w: max(0, rect.maxX - right), h: max(0, rect.h))
        drawFacts(fit: fit, into: s, rect: facts, theme: theme)
        return y + max(fit.rows + 1, 3)
    }

    private func drawFacts(fit: Widgets.PictureFit, into s: Surface, rect: Rect, theme: Theme) {
        guard rect.w > Self.leastFactsWidth, rect.h > 0 else { return }
        // Only where reduced, as single pixels are then not visible.
        let scale = fit.isReduced ? "  ·  " + t("shown at 1:%d", fit.scale) : ""
        let size = "\(picture.width)×\(picture.height)  " + tn("%d colour(s)", picture.declaredColours) + scale
        s.text(rect.x, rect.y, size, Style(fg: theme.dim, bg: theme.appBg))
        for (at, entry) in picture.palette.prefix(max(0, rect.h - 1)).enumerated() {
            let y = rect.y + 1 + at
            let x = Widgets.swatch(s, x: rect.x, y: y, colour: entry.colour, width: 2, theme: theme)
            let tone = entry.colour == nil ? theme.faint : theme.text
            s.text(x + 1, y, entry.colour ?? t("none"), Style(fg: tone, bg: theme.appBg))
        }
    }
}
