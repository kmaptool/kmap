import Foundation

/// The types of another style, with the selected drawing beside the current one.
@MainActor
struct IconDonorTypesView {
    private static let comparisonRows = 6...14

    let screen: IconDonorScreen
    let theme: Theme

    private var faint: Style { Style(fg: theme.faint, bg: theme.appBg) }

    func draw(into s: Surface, rect: Rect) {
        let sections = screen.matching
        let top = screen.filter.drawHeader(
            into: s,
            trailing: t("%d of %d", sections.count, screen.donor.sections.count),
            trailingStyle: faint,
            rect: rect,
            y: rect.y,
            theme: theme
        )
        guard !sections.isEmpty else {
            s.text(rect.x, top, screen.message ?? screen.filter.nothingMatches, faint)
            return
        }

        let rows = Self.comparisonRows
        let height = max(1, rect.maxY - top - min(rows.upperBound, max(rows.lowerBound, rect.h / 2)) - 1)
        drawList(sections, into: s, rect: Rect(x: rect.x, y: top, w: rect.w, h: height))
        guard let section = sections[safe: screen.filter.list.selected] else { return }
        let y = top + height + 1
        compare(with: section.picture, into: s, rect: Rect(x: rect.x, y: y, w: rect.w, h: rect.maxY - y))
    }

    private func drawList(_ sections: [TypSection], into s: Surface, rect: Rect) {
        for (row, index) in screen.filter.list.window(count: sections.count, visible: rect.h).enumerated() {
            let section = sections[index]
            Widgets.row(
                s,
                rect: Rect(x: rect.x, y: rect.y + row, w: rect.w - 1, h: 1),
                y: rect.y + row,
                text: "\(section.hex)  \(section.name(preferringRussian: false) ?? section.russianLabel ?? "")",
                trailing: section.picture.map { "\($0.width)×\($0.height)" } ?? "",
                theme: theme,
                selected: index == screen.filter.list.selected
            )
        }
        Widgets.scrollHint(
            s,
            rect: rect,
            offset: screen.filter.list.offset,
            count: sections.count,
            visible: rect.h,
            theme: theme
        )
    }

    private func compare(with incoming: XpmBlock?, into s: Surface, rect: Rect) {
        guard rect.h > 2 else { return }
        s.hline(rect.x, rect.y, rect.w, Glyph.h, Style(fg: theme.rule, bg: theme.appBg))
        let current = screen.target?.picture
        let comparison = PictureComparison(current: current, incoming: incoming, theme: theme)
        let area = Rect(x: rect.x, y: rect.y + 1, w: rect.w, h: rect.h - 1)
        let y = comparison.draw(into: s, rect: area)
        guard y < rect.maxY else { return }
        s.text(rect.x, y, facts(current), faint)
        s.text(comparison.rightColumn(in: area), y, facts(incoming), faint)

        guard let current, let incoming, y + 1 < rect.maxY,
            current.width != incoming.width || current.height != incoming.height
        else { return }
        let text = t("different size — it will be used as it is, not scaled to fit")
        s.text(rect.x, y + 1, text, Style(fg: theme.warn, bg: theme.appBg))
    }

    private func facts(_ picture: XpmBlock?) -> String {
        guard let picture else { return t("no drawing") }
        return "\(picture.width)×\(picture.height), " + tn("%d colour(s)", picture.declaredColours)
    }
}
