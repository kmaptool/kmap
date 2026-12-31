import Foundation

/// The path of a picture file, and its icon beside the current one.
@MainActor
struct IconDonorFileView {
    let screen: IconDonorScreen
    let theme: Theme

    func draw(into s: Surface, rect: Rect) {
        let faint = Style(fg: theme.faint, bg: theme.appBg)
        let explanation = t(
            "A picture is read at %@ — the size of the drawing "
                + "it would replace. PNG, JPEG, TIFF, GIF and BMP work, and SVG "
                + "where the system can draw it. `~` is expanded.",
            "\(screen.iconSize)×\(screen.iconSize)"
        )
        var y = Paragraph.draw(s, explanation, x: rect.x, y: rect.y, width: rect.w, style: faint) + 1
        s.text(rect.x, y, t("Path:"), Style(fg: theme.text, bg: theme.appBg))
        let row = Rect(x: rect.x, y: y + 1, w: rect.w, h: 1)
        DraftLine.draw(s, "", draft: screen.file.path, rect: row, labelStyle: faint, theme: theme)
        y += 3
        guard let icon = screen.file.icon else {
            if let message = screen.file.message {
                Paragraph.draw(message, theme.danger, into: s, rect: rect, y: y, theme: theme)
            }
            return
        }

        let area = Rect(x: rect.x, y: y, w: rect.w, h: rect.maxY - y - 1)
        let comparison = PictureComparison(current: screen.target?.picture, incoming: icon.block, theme: theme)
        y = comparison.draw(into: s, rect: area)
        guard y < rect.maxY else { return }
        let size = "\(icon.block.width)×\(icon.block.height), " + tn("%d colour(s)", icon.paletteSize)
        s.text(comparison.rightColumn(in: area), y, size, faint)
        y += 1
        // What the import has lost.
        for warning in icon.warnings where y < rect.maxY {
            y = Paragraph.draw(warning, theme.warn, into: s, rect: rect, y: y, theme: theme)
        }
        if icon.warnings.isEmpty, y < rect.maxY {
            let text = t("read at its own size, nothing scaled and no colour lost")
            s.text(rect.x, y, text, Style(fg: theme.ok, bg: theme.appBg))
        }
    }
}
