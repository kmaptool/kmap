import Foundation

/// The day and night look of a type above its fields: its pictures, or its colours without any.
struct TypeSamples {
    private static let gap = 4
    private static let mostColourRows = 6
    private static let lineWidth = 12...40
    private static let swatchWidth = 16

    let section: TypSection
    let day: XpmBlock?
    let night: XpmBlock?
    let theme: Theme

    private var faint: Style { Style(fg: theme.faint, bg: theme.appBg) }
    private var dim: Style { Style(fg: theme.dim, bg: theme.appBg) }

    /// - Returns: the next free row.
    func draw(into s: Surface, rect: Rect, room: Int) -> Int {
        // The caption, the size and an empty row.
        let rows = room - 3
        guard let day else { return drawColours(into: s, rect: rect, rows: rows) }
        guard rows >= 1 else { return rect.y }
        let columns = night == nil ? rect.w : max(2, (rect.w - Self.gap) / 2)
        // A larger picture is reduced by a whole factor.
        let fit = Widgets.pictureFit(day, maxColumns: columns, maxRows: rows)
        guard fit.rows > 0 else { return rect.y }

        func draw(_ picture: XpmBlock, _ caption: String, x: Int) -> Int {
            s.text(x, rect.y, caption, faint)
            return Widgets.picture(
                s,
                x: x,
                y: rect.y + 1,
                picture,
                background: theme.appBg,
                maxColumns: columns,
                maxRows: rows
            )
        }
        var used = draw(day, t("day"), x: rect.x)
        if let night { used = max(used, draw(night, t("night"), x: rect.x + fit.columns + Self.gap)) }

        let scale = fit.isReduced ? "  ·  " + t("shown at 1:%d", fit.scale) : ""
        let size = "\(day.width)×\(day.height)  " + tn("%d colour(s)", day.declaredColours)
        s.text(rect.x, rect.y + 1 + used, size + scale, dim)
        return rect.y + used + 3
    }

    private func drawColours(into s: Surface, rect: Rect, rows: Int) -> Int {
        let slots = section.colourSlots
        guard slots.day.contains(where: { $0.colour != nil }) else { return rect.y }
        let rows = max(1, min(rows, Self.mostColourRows))
        let width = min(
            max(Self.lineWidth.lowerBound, (rect.w - 6) / 2),
            section.kind == .line ? Self.lineWidth.upperBound : Self.swatchWidth
        )
        let nightX = rect.x + width + Self.gap

        s.text(rect.x, rect.y, t("day"), faint)
        if !slots.night.isEmpty { s.text(nightX, rect.y, t("night"), faint) }
        draw(slots.day, into: s, rect: Rect(x: rect.x, y: rect.y + 1, w: width, h: rows))
        draw(slots.night, into: s, rect: Rect(x: nightX, y: rect.y + 1, w: width, h: rows))

        if let lineWidth = section.lineWidth {
            let border = section.borderWidth.map { ", " + t("border %d", $0) } ?? ""
            s.text(rect.x, rect.y + 1 + rows, t("width %d", lineWidth) + border, dim)
        }
        return rect.y + rows + 3
    }

    private func draw(_ slots: [TypColourSlot], into s: Surface, rect: Rect) {
        guard let fill = slots.first?.colour else { return }
        if section.kind == .line {
            Widgets.lineSample(
                s,
                rect: rect,
                fill: fill,
                casing: slots.dropFirst().first?.colour,
                width: section.lineWidth,
                border: section.borderWidth,
                background: theme.appBg
            )
            return
        }
        for y in rect.y..<rect.maxY {
            Widgets.swatch(s, x: rect.x, y: y, colour: fill, width: rect.w, theme: theme)
        }
    }
}
