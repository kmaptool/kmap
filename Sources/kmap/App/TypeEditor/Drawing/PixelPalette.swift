import Foundation

struct PixelPalette {
    /// Not drawn in a narrower column.
    private static let leastWidth = 12

    let picture: XpmBlock
    let layout: PixelLayout
    let selected: Int
    let isFocused: Bool
    let theme: Theme

    func draw(into s: Surface, right: Int) {
        let x = layout.palette.x
        guard x < right - Self.leastWidth else { return }
        let width = min(right - x, PixelLayout.paletteWidth)
        for row in 0..<layout.shownColours {
            let index = layout.firstColour + row
            guard let colour = picture.palette[safe: index].map(\.colour) else { return }
            let isSelected = index == selected
            let bg = isSelected ? theme.selectionBg : theme.appBg
            let y = layout.palette.y + row
            s.fill(Rect(x: x, y: y, w: width, h: 1), Style(fg: theme.text, bg: bg))
            let pointer = Style(
                fg: isFocused ? theme.accent : theme.faint(on: bg),
                bg: bg,
                bold: isFocused && isSelected
            )
            var end = s.text(x, y, Widgets.marker(isSelected), pointer)
            end = Widgets.swatch(s, x: end, y: y, colour: colour, width: 3, theme: theme, ground: bg) + 1
            s.text(end, y, colour ?? t("none"), Style(fg: colour == nil ? theme.faint(on: bg) : theme.text, bg: bg))
        }
    }
}
