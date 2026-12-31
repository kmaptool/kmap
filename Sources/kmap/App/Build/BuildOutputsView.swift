import Foundation

struct BuildOutputsView {
    /// For the log.
    private static let rowsBelow = 2

    let outputs: [BuildOutput]
    let theme: Theme

    /// - Returns: the row after.
    func draw(into s: Surface, rect: Rect, y top: Int) -> Int {
        let dim = Style(fg: theme.dim, bg: theme.appBg)
        let bottom = rect.maxY - Self.rowsBelow
        let rows = bottom - (top + 1)
        let isCut = outputs.count > rows
        let caption = isCut ? t("files written") + " · \(outputs.count)" : t("files written")
        s.sectionRule(rect, top, caption, labelStyle: dim, ruleStyle: Style(fg: theme.rule, bg: theme.appBg))

        var y = top + 1
        // The last row has the number of the files left out.
        let shown = isCut ? max(0, rows - 1) : outputs.count
        for output in outputs.prefix(shown) {
            let size = Fmt.bytes(output.size)
            let name = truncateMiddle(output.name, to: max(0, rect.w - size.count - 2))
            s.text(rect.x, y, name, Style(fg: theme.ok, bg: theme.appBg, bold: true))
            s.textRight(rect.maxX, y, size, dim)
            y += 1
        }
        if isCut, rows > 0 {
            let left = outputs.count - shown
            s.text(rect.x, y, shown == 0 ? tn("%d file(s)", left) : tn("and %d more", left), dim)
            y += 1
        }
        guard let folder = outputs.first?.url.deletingLastPathComponent(), y < rect.maxY - 1 else { return y }
        let path = truncateMiddle(PathText.display(folder), to: rect.w)
        s.text(rect.x, y, path, Style(fg: theme.faint, bg: theme.appBg))
        return y + 2
    }
}
