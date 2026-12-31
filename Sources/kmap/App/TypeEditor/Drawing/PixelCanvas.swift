import Foundation

/// The visible part of the picture, with rulers on 2 sides.
struct PixelCanvas {
    /// A mark at every 5th pixel.
    private static let rulerStep = 5
    /// Marks are black on colours of a greater luminance.
    private static let lightThreshold = 140

    let picture: XpmBlock
    let grid: PixelGrid
    let layout: PixelLayout
    let cursor: (x: Int, y: Int)
    let isFocused: Bool
    let theme: Theme

    func draw(into s: Surface) {
        let faint = Style(fg: theme.faint, bg: theme.appBg)
        let origin = layout.canvas
        for x in layout.columns where x % Self.rulerStep == 0 {
            s.text(origin.x + (x - layout.first.x) * 2, origin.y - 1, String(format: "%-2d", x), faint)
        }
        for y in layout.rows {
            let row = origin.y + y - layout.first.y
            if y % Self.rulerStep == 0 { s.textRight(origin.x - 1, row, "\(y)", faint) }
            for x in layout.columns { draw(x, y, into: s, cell: (origin.x + (x - layout.first.x) * 2, row)) }
        }
    }

    private func draw(_ x: Int, _ y: Int, into s: Surface, cell: (x: Int, y: Int)) {
        let colour = picture.palette[safe: grid.rows[y][x]]?.colour.flatMap(Color.hex)
        // A clear pixel is part of a checkerboard.
        let background = colour ?? ((x + y) % 2 == 0 ? theme.rule : theme.panelBg)
        s.fill(Rect(x: cell.x, y: cell.y, w: 2, h: 1), Style(fg: background, bg: background))

        if x == cursor.x, y == cursor.y {
            let ink = isFocused ? contrast(with: colour) : theme.faint
            s.put(cell.x, cell.y, "▏", Style(fg: ink, bg: background, bold: true))
            s.put(cell.x + 1, cell.y, "▕", Style(fg: ink, bg: background, bold: true))
        } else if x % Self.rulerStep == 0, y % Self.rulerStep == 0 {
            s.put(cell.x, cell.y, Glyph.dot, Style(fg: contrast(with: colour), bg: background))
        }
    }

    /// Black or white, by the luminance of Rec. 601.
    private func contrast(with colour: Color?) -> Color {
        guard case .rgb(let r, let g, let b)? = colour?.kind else { return theme.strong }
        let luminance = (299 * Int(r) + 587 * Int(g) + 114 * Int(b)) / 1000
        return luminance > Self.lightThreshold ? .rgb(0, 0, 0) : .rgb(255, 255, 255)
    }
}
