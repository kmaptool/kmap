import Foundation

@MainActor
struct DrawOrderView {
    private static let leastWidthForTags = 60

    let screen: DrawOrderScreen
    let theme: Theme

    func draw(into s: Surface, rect: Rect) {
        let faint = Style(fg: theme.faint, bg: theme.appBg)
        guard let source = screen.document.source, !screen.rows.isEmpty else {
            s.text(rect.x, rect.y, t("this TYP declares no draw order"), faint)
            return
        }
        let explanation = t(
            "Polygons are painted level by level: level 1 first, every later level on top of it. Within a level the order does not matter."
        )
        let top = Paragraph.draw(s, explanation, x: rect.x, y: rect.y, width: rect.w, style: faint) + 1

        // The last row is for the message.
        drawRows(of: source, into: s, rect: Rect(x: rect.x, y: top, w: rect.w, h: max(1, rect.maxY - top - 1)))
        guard let level = screen.level else {
            screen.notice.draw(into: s, rect: rect, theme: theme)
            return
        }
        DraftLine.draw(
            s,
            t("move to level") + ": ",
            draft: level.text,
            rect: Rect(x: rect.x, y: rect.maxY - 1, w: rect.w, h: 1),
            labelStyle: Style(fg: theme.text, bg: theme.appBg),
            theme: theme
        )
    }

    /// The last column is for the scroll hint.
    private func drawRows(of source: TypSource, into s: Surface, rect: Rect) {
        let rows = screen.rows
        for (row, index) in screen.list.window(count: rows.count, visible: rect.h).enumerated() {
            let y = rect.y + row
            switch rows[index] {
            case .caption(let caption):
                let rule = Style(fg: theme.rule, bg: theme.appBg)
                s.sectionRule(rect, y, caption, labelStyle: Style(fg: theme.dim, bg: theme.appBg), ruleStyle: rule)
            case .polygon(let code, _):
                let section = source.section(.polygon, code)
                let isSelected = index == screen.list.selected
                let area = Rect(x: rect.x, y: y, w: rect.w - 1, h: 1)
                draw(code, section, isSelected: isSelected, into: s, rect: area)
            }
        }
        Widgets.scrollHint(
            s,
            rect: rect,
            offset: screen.list.offset,
            count: rows.count,
            visible: rect.h,
            theme: theme
        )
    }

    /// The code, the day colour, the name and the tag.
    private func draw(
        _ code: Int,
        _ section: TypSection?,
        isSelected: Bool,
        into s: Surface,
        rect: Rect
    ) {
        let y = rect.y
        let bg = isSelected ? theme.selectionBg : theme.appBg
        s.fill(rect, Style(fg: theme.text, bg: bg))
        var x = s.text(rect.x, y, Widgets.marker(isSelected), Style(fg: theme.accent, bg: bg))
        x = s.text(x, y, String(format: "0x%02x", code), Style(fg: theme.dim, bg: bg)) + 2
        let colour = section?.representativeColours.day
        x = Widgets.swatch(s, x: x, y: y, colour: colour, width: 3, theme: theme, ground: bg) + 2

        let isRussian = L10n.current == .ru
        let name = section.flatMap {
            $0.name(preferringRussian: isRussian) ?? GarminStandard.meaning(.polygon, code, russian: isRussian)
        }
        let noName =
            section == nil ? t("not styled by this TYP — the device draws its own") : t("no name")
        var limit = rect.maxX - x
        if let tag = screen.tags[code], rect.w > Self.leastWidthForTags {
            let width = min(tag.count, rect.w / 3)
            s.textRight(rect.maxX, y, truncate(tag, to: width), Style(fg: theme.faint(on: bg), bg: bg))
            limit -= width + 2
        }
        let style = Style(fg: name == nil ? theme.faint(on: bg) : theme.text, bg: bg)
        s.text(x, y, name ?? noName, style, limit: max(0, limit))
    }
}
