import Foundation

@MainActor
struct RegionBasketPanel {
    private static let labelWidth = 13
    private static let footerRows = 3

    let basket: RegionBasket
    let sizes: ExtractSizes
    let theme: Theme

    func draw(into s: Surface, rect: Rect, _ index: RegionIndex) {
        let text = Style(fg: theme.text, bg: theme.appBg)
        let faint = Style(fg: theme.faint, bg: theme.appBg)
        s.text(rect.x, rect.y, t("building together"), Style(fg: theme.strong, bg: theme.appBg, bold: true))

        var y = rect.y + 2
        for (at, id) in basket.ids.enumerated() {
            guard y < rect.maxY - Self.footerRows else {
                s.text(rect.x, y, t("… and %d more", basket.count - at), faint)
                y += 1
                break
            }
            s.text(rect.x, y, truncate(index.region(id)?.name ?? id, to: rect.w - 10), text)
            if let size = sizes[id] { s.textRight(rect.maxX, y, Fmt.bytes(size), faint) }
            y += 1
        }

        y = max(y + 1, rect.maxY - Self.footerRows)
        guard y < rect.maxY else { return }
        s.hline(rect.x, y, rect.w, Glyph.h, Style(fg: theme.rule, bg: theme.appBg))
        let (bytes, isWhole) = basket.download(sizes)
        s.text(rect.x, y + 1, t("to download"), faint, limit: Self.labelWidth)
        s.text(rect.x + Self.labelWidth, y + 1, Fmt.bytes(bytes) + (isWhole ? "" : " +"), text)
        guard y + 2 < rect.maxY else { return }
        s.text(rect.x, y + 2, t("⏎ builds one map · c clears"), faint)
    }
}
