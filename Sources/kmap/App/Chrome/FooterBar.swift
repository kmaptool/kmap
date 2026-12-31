import Foundation

/// The last row: the keys of the screen, and the version where it fits.
struct FooterBar {
    let surface: Surface
    let theme: Theme

    func draw(_ hints: [Hint], width: Int, y: Int) {
        let bar = Style(fg: theme.footerFg, bg: theme.footerBg)
        surface.fill(Rect(x: 0, y: y, w: width, h: 1), bar)

        let room = width - 2 * Chrome.inset
        let version = Version.full
        let whole = HintFit.whole(hints, into: room - version.count - Chrome.inset - HintFit.spacing)
        var x = Chrome.inset
        for hint in whole ?? HintFit.shortened(hints, into: room) {
            if hint.key.isEmpty {
                x = surface.text(x, y, hint.label, bar.with(fg: theme.dim))
            } else {
                x = surface.text(x, y, hint.key, bar.with(fg: theme.accent, bold: true))
                x = surface.text(x + HintFit.gap, y, hint.label, bar)
            }
            x += HintFit.spacing
        }
        if whole != nil { surface.textRight(width - Chrome.inset, y, version, bar.with(fg: theme.dim)) }
    }
}
