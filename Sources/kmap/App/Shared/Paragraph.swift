import Foundation

/// Wrapped text down to `maxY`, with an ellipsis where it is cut.
enum Paragraph {
    /// - Returns: the next free row.
    @discardableResult
    static func draw(
        _ s: Surface,
        _ text: String,
        x: Int,
        y: Int,
        width: Int,
        style: Style,
        maxY: Int = .max
    ) -> Int {
        let lines = wrapText(text, width: width), room = maxY == .max ? lines.count : max(0, maxY - y)
        for (row, line) in lines.prefix(room).enumerated() {
            let isCut = row == room - 1 && lines[room...].contains { !$0.isEmpty }
            s.text(x, y + row, isCut ? truncate(line + String(Glyph.ellipsis), to: width) : line, style)
        }
        return y + min(room, lines.count)
    }

    /// Within `rect`, on the background of the screens.
    @discardableResult
    static func draw(_ text: String, _ tone: Color, into s: Surface, rect: Rect, y: Int, theme: Theme) -> Int {
        let style = Style(fg: tone, bg: theme.appBg)
        return draw(s, text, x: rect.x, y: y, width: rect.w, style: style, maxY: rect.maxY)
    }
}
