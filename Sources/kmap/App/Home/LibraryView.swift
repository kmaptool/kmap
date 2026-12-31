import Foundation

@MainActor
struct LibraryView {
    let screen: LibraryScreen
    let theme: Theme
    let root: URL

    func draw(into s: Surface, rect: Rect) {
        s.text(rect.x, rect.y, PathText.display(root), Style(fg: theme.dim, bg: theme.appBg))
        s.hline(rect.x, rect.y + 1, rect.w, Glyph.h, Style(fg: theme.rule, bg: theme.appBg))
        let body = Rect(x: rect.x, y: rect.y + 2, w: rect.w, h: rect.h - 2)
        if screen.maps.isEmpty {
            drawEmpty(into: s, rect: body)
        } else {
            drawList(into: s, rect: body)
        }
        screen.notice.draw(into: s, rect: rect, theme: theme)
    }

    private func drawEmpty(into s: Surface, rect: Rect) {
        let faint = Style(fg: theme.faint, bg: theme.appBg)
        s.text(rect.x, rect.y + 1, t("no maps built yet"), faint)
        let how = t(
            "Build one from the main menu. Finished maps land here as .img files; "
                + "copy one to Garmin/ on the device or its SD card to install it."
        )
        Paragraph.draw(s, how, x: rect.x, y: rect.y + 3, width: rect.w, style: faint)
    }

    private func drawList(into s: Surface, rect: Rect) {
        let height = max(1, rect.h - 3)
        let count = screen.maps.count
        for (row, index) in screen.list.window(count: count, visible: height).enumerated() {
            let map = screen.maps[index]
            let trailing = "\(Fmt.bytes(map.bytes))   \(map.shownDate)"
            // Cut in the middle, as the maps of 1 folder differ at the end.
            let room = rect.w - 1 - Widgets.markerWidth - trailing.count - 2
            Widgets.row(
                s,
                rect: Rect(x: rect.x, y: rect.y + row, w: rect.w - 1, h: 1),
                y: rect.y + row,
                text: truncateMiddle(map.name(under: root), to: room),
                trailing: trailing,
                theme: theme,
                selected: index == screen.list.selected
            )
        }
        Widgets.scrollHint(
            s,
            rect: Rect(x: rect.x, y: rect.y, w: rect.w, h: height),
            offset: screen.list.offset,
            count: count,
            visible: height,
            theme: theme
        )
    }
}
