import Foundation

/// An in-memory grid of styled cells. Screens draw into it; `compose()` emits a full ANSI
/// frame.
final class Surface {
    private(set) var width = 0
    private(set) var height = 0
    private var cells: [Cell] = []

    /// Whether `compose()` emits 24-bit colour or folds it onto the 256-entry palette.
    var trueColour = TerminalCapabilities.trueColour

    var bounds: Rect { Rect(x: 0, y: 0, w: width, h: height) }

    func resize(_ w: Int, _ h: Int) {
        guard w != width || h != height else { return }
        width = max(0, w)
        height = max(0, h)
        cells = Array(repeating: Cell(), count: width * height)
    }

    func clear(_ style: Style) {
        for i in cells.indices { cells[i] = Cell(ch: " ", style: style) }
    }

    @inline(__always)
    private func inBounds(_ x: Int, _ y: Int) -> Bool {
        x >= 0 && y >= 0 && x < width && y < height
    }

    /// The cell at a position, or nil outside the grid.
    func cell(_ x: Int, _ y: Int) -> Cell? {
        guard inBounds(x, y) else { return nil }
        return cells[y * width + x]
    }

    /// The grid as plain text, one line per row with trailing spaces removed. For tests,
    /// not for the renderer.
    func asText() -> String {
        (0..<height).map { y in
            String((0..<width).map { x in cells[y * width + x].ch })
                .replacingOccurrences(of: "\u{0}", with: " ")
        }
        .map { line in
            String(line.reversed().drop(while: { $0 == " " }).reversed())
        }
        .joined(separator: "\n")
    }

    // MARK: Drawing

    /// The second column of a wide character. Nothing is sent for it: the terminal
    /// drew it with the first. `asText` shows it as a space.
    static let wideFiller: Character = "\u{0}"

    func put(_ x: Int, _ y: Int, _ ch: Character, _ style: Style) {
        guard inBounds(x, y) else { return }
        let at = y * width + x
        // Half a wide character left behind would put the row a column out.
        if cells[at].ch == Self.wideFiller, x > 0 {
            cells[at - 1].ch = " "
        } else if x + 1 < width, cells[at + 1].ch == Self.wideFiller {
            cells[at + 1].ch = " "
        }
        // Every character on screen passes here, which is where a console that cannot
        // draw one is given something it can.
        cells[at] = Cell(ch: Glyph.drawable(ch), style: style)
    }

    /// Draws text starting at (x, y), clipped to `limit` columns and the surface bounds.
    /// Control characters are never stored: they would reach the terminal verbatim.
    @discardableResult
    func text(_ x: Int, _ y: Int, _ string: String, _ style: Style, limit: Int = .max) -> Int {
        guard y >= 0, y < height else { return x }
        let available = width - x
        guard available > 0 else { return x }
        var cx = x
        let stopX = x + min(limit, available)
        // Measured as drawn; what does not fit ends in an ellipsis.
        var string = Self.drawable(string)
        if Text.cellWidth(string) > stopX - x {
            Surface.noteClipped(at: x, y, string)
            string = truncate(string, to: stopX - x)
        }
        for ch in string {
            switch Text.cellWidth(ch) {
            case 0:
                continue
            case 2:
                put(cx, y, ch, style)
                put(cx + 1, y, Self.wideFiller, style)
                cx += 2
            default:
                put(cx, y, ch, style)
                cx += 1
            }
        }
        return cx
    }

    /// The text as the terminal is given it: a tab as spaces, control characters left out.
    private static func drawable(_ string: String) -> String {
        let plain = string.unicodeScalars.allSatisfy { !Text.isControl($0) }
        guard !plain else { return string }
        var out = ""
        for ch in string {
            if ch == "\t" {
                out += String(repeating: " ", count: Text.tabWidth)
            } else if let scalar = ch.unicodeScalars.first, Text.isControl(scalar) {
                continue
            } else {
                out.append(ch)
            }
        }
        return out
    }

    /// Draws text right-aligned so that it ends at `rightEdge` (exclusive).
    @discardableResult
    func textRight(_ rightEdge: Int, _ y: Int, _ string: String, _ style: Style) -> Int {
        let x = max(0, rightEdge - Text.cellWidth(string))
        return text(x, y, string, style)
    }

    func fill(_ rect: Rect, _ style: Style, _ ch: Character = " ") {
        guard rect.w > 0, rect.h > 0 else { return }
        for yy in rect.y..<rect.maxY {
            for xx in rect.x..<rect.maxX {
                put(xx, yy, ch, style)
            }
        }
    }

    func hline(_ x: Int, _ y: Int, _ length: Int, _ ch: Character, _ style: Style) {
        guard length > 0 else { return }
        for i in 0..<length { put(x + i, y, ch, style) }
    }

    func vline(_ x: Int, _ y: Int, _ length: Int, _ ch: Character, _ style: Style) {
        guard length > 0 else { return }
        for i in 0..<length { put(x, y + i, ch, style) }
    }

    /// Square box with an optional inline title.
    func box(_ rect: Rect, _ style: Style, title: String? = nil, titleStyle: Style? = nil) {
        guard rect.w >= 2, rect.h >= 2 else { return }
        let x0 = rect.x, y0 = rect.y, x1 = rect.maxX - 1, y1 = rect.maxY - 1
        put(x0, y0, Glyph.tl, style)
        put(x1, y0, Glyph.tr, style)
        put(x0, y1, Glyph.bl, style)
        put(x1, y1, Glyph.br, style)
        hline(x0 + 1, y0, rect.w - 2, Glyph.h, style)
        hline(x0 + 1, y1, rect.w - 2, Glyph.h, style)
        for yy in (y0 + 1)..<y1 {
            put(x0, yy, Glyph.v, style)
            put(x1, yy, Glyph.v, style)
        }
        if let title, !title.isEmpty {
            text(x0 + 2, y0, " \(title) ", titleStyle ?? style, limit: max(0, rect.w - 4))
        }
    }

    /// A section caption: dim uppercase label followed by a hairline rule to the right edge.
    func sectionRule(_ rect: Rect, _ y: Int, _ caption: String, labelStyle: Style, ruleStyle: Style) {
        let label = caption.uppercased()
        let end = text(rect.x, y, label, labelStyle, limit: rect.w)
        let ruleStart = end + 1
        if ruleStart < rect.maxX {
            hline(ruleStart, y, rect.maxX - ruleStart, Glyph.h, ruleStyle)
        }
    }

    // MARK: The frame

    /// The full-frame ANSI string, with a style written only where it changes.
    func compose() -> String {
        var out = "\u{1B}[H"
        out.reserveCapacity(width * height + 256)
        for y in 0..<height {
            out += "\u{1B}[\(y + 1);1H"
            var lastStyle: Style? = nil
            for x in 0..<width {
                let cell = cells[y * width + x]
                if cell.ch == Self.wideFiller { continue }
                if lastStyle != cell.style {
                    out += cell.style.sgr(trueColour: trueColour)
                    lastStyle = cell.style
                }
                out.append(cell.ch)
            }
            out += "\u{1B}[0m"
        }
        return out
    }
}
