import Foundation

/// The colours of a line or a polygon by day and by night. For a line also its width and a sample.
struct TypeColourDetail {
    private static let sampleWidth = 32
    private static let sampleRows = 8

    let section: TypSection
    let hasSample: Bool

    /// - Returns: the row after.
    func draw(into s: Surface, rect: Rect, theme: Theme) -> Int {
        guard !section.colours.isEmpty else { return rect.y }
        var x = rect.x
        for colour in section.colours {
            guard x < rect.maxX - 10 else { break }
            x = Widgets.swatch(s, x: x, y: rect.y, colour: colour, width: 2, theme: theme)
            x = s.text(x + 1, rect.y, colour ?? t("none"), Style(fg: theme.text, bg: theme.appBg)) + 2
        }
        if let width = section.lineWidth {
            let border = section.borderWidth.map { ", " + t("border %d", $0) } ?? ""
            s.textRight(rect.maxX, rect.y, t("width %d", width) + border, Style(fg: theme.dim, bg: theme.appBg))
        }
        guard hasSample, rect.h > 2 else { return rect.y + 2 }
        return rect.y + drawSample(into: s, rect: rect, theme: theme) + 2
    }

    /// - Returns: the number of its rows.
    private func drawSample(into s: Surface, rect: Rect, theme: Theme) -> Int {
        let day = section.colourSlots.day
        let area = Rect(
            x: rect.x,
            y: rect.y + 1,
            w: min(rect.w, Self.sampleWidth),
            h: min(rect.h - 1, Self.sampleRows)
        )
        return Widgets.lineSample(
            s,
            rect: area,
            fill: day.first?.colour,
            casing: day.dropFirst().first?.colour,
            width: section.lineWidth,
            border: section.borderWidth,
            background: theme.appBg
        )
    }
}
