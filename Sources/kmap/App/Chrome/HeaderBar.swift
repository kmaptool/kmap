import Foundation

/// The first row: the title, the clock and the load of the machine.
struct HeaderBar {
    private static let memoryWarningFraction = 0.9

    let surface: Surface
    let theme: Theme

    func draw(title: String, load: MachineLoad, width: Int) {
        let bar = Style(fg: theme.headerFg, bg: theme.headerBg)
        surface.fill(Rect(x: 0, y: 0, w: width, h: 1), bar)

        var x = surface.text(Chrome.inset, 0, "kmap", bar.with(fg: theme.accent, bold: true))
        x = surface.text(x + 1, 0, String(Glyph.dot), bar.with(fg: theme.faint(on: theme.headerBg))) + 1
        // Up to the clock.
        let clock = Fmt.clock()
        let titleEnd = surface.text(x, 0, truncate(title, to: max(0, width - 4 - clock.count - x)), bar)

        let pieces = Widgets.headerRight(width: width, titleEnds: titleEnd - 1, clock: clock, load: load)
        for (i, piece) in pieces.enumerated() {
            let style: Style
            if i == 0 {
                style = bar.with(fg: theme.dim)
            } else if piece.text.hasSuffix(t("GB")), load.memoryFraction > Self.memoryWarningFraction {
                style = bar.with(fg: theme.warn, bold: true)
            } else {
                style = bar.with(fg: theme.faint(on: theme.headerBg))
            }
            surface.textRight(piece.endsAt, 0, piece.text, style)
        }
    }
}
