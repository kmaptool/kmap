import Foundation

/// The list of the regions, with the selected region or the basket beside it.
@MainActor
struct RegionPickerView {
    private static let leastWidthForPanel = 92
    private static let panelWidth = 38
    private static let gutter = 3

    let screen: RegionPickerScreen
    let theme: Theme
    let frame: Int

    private var message: String? { screen.message ?? screen.failure }

    func draw(into s: Surface, rect: Rect, _ loader: RegionIndexLoader) {
        let index = loader.index
        if index.regions.isEmpty, drawNoIndex(loader.state, into: s, rect: rect) { return }
        drawHeader(into: s, rect: rect, index)

        // The last row is for the message, if any.
        let height = rect.h - 2 - (message == nil ? 0 : 1)
        guard height > 0 else { return }
        let y = rect.y + 2
        let regions = screen.visibleRegions(index)
        let hasPanel = rect.w >= Self.leastWidthForPanel
        let width = rect.w - (hasPanel ? Self.panelWidth + Self.gutter : 0)
        drawList(regions, into: s, rect: Rect(x: rect.x, y: y, w: width, h: height))
        if hasPanel, !(screen.basket.isEmpty && regions.isEmpty) {
            let panel = Rect(x: rect.x + width + Self.gutter, y: y, w: Self.panelWidth, h: height)
            s.vline(panel.x - 2, panel.y, panel.h, Glyph.v, Style(fg: theme.rule, bg: theme.appBg))
            if !screen.basket.isEmpty {
                RegionBasketPanel(basket: screen.basket, sizes: screen.sizes, theme: theme)
                    .draw(into: s, rect: panel, index)
            } else if let region = regions[safe: screen.list.selected] {
                RegionPanel(region: region, sizes: screen.sizes, theme: theme, frame: frame)
                    .draw(into: s, rect: panel, index)
            }
        }
        if let message {
            Notice.draw(message, Style(fg: theme.warn, bg: theme.appBg), into: s, rect: rect)
        }
    }

    /// - Returns: false where there is no message.
    private func drawNoIndex(_ state: RegionIndexState, into s: Surface, rect: Rect) -> Bool {
        switch state {
        case .loading:
            let message = t("Fetching the region index from Geofabrik %@", String(Widgets.spinner(frame)))
            Widgets.notice(s, rect: rect, title: t("loading"), message: message, theme: theme)
        case .failed(let error):
            Widgets.notice(
                s,
                rect: rect,
                title: t("index unavailable"),
                message: error + "\n\n" + t("Press r to try again."),
                theme: theme,
                tone: theme.danger
            )
        case .idle, .ready: return false
        }
        return true
    }

    /// The path of the list or the search, and the total of the basket.
    private func drawHeader(into s: Surface, rect: Rect, _ index: RegionIndex) {
        var summary = ""
        if !screen.basket.isEmpty {
            summary = "  \(Glyph.dot) " + tn("%d marked", screen.basket.count)
            let (bytes, isWhole) = screen.basket.download(screen.sizes)
            if bytes > 0 { summary += ", \(Fmt.bytes(bytes))" + (isWhole ? "" : "+") }
        }
        let area = Rect(x: rect.x, y: rect.y, w: max(rect.w / 2, rect.w - Text.cellWidth(summary)), h: 1)
        let x: Int
        if screen.search.showing {
            x = screen.search.draw(into: s, rect: area, theme: theme)
        } else {
            let path = truncate(index.breadcrumb(screen.currentID), to: area.w)
            x = s.text(area.x, area.y, path, Style(fg: theme.dim, bg: theme.appBg))
        }
        let style = Style(fg: theme.accent, bg: theme.appBg, bold: true)
        s.text(x, rect.y, truncate(summary, to: max(0, rect.maxX - x)), style)
        s.hline(rect.x, rect.y + 1, rect.w, Glyph.h, Style(fg: theme.rule, bg: theme.appBg))
    }

    private func drawList(_ regions: [Region], into s: Surface, rect: Rect) {
        let isSearch = !screen.search.query.isEmpty
        guard !regions.isEmpty else {
            let text = isSearch ? screen.search.nothingMatches : t("no sub-regions here")
            s.text(rect.x, rect.y, text, Style(fg: theme.faint, bg: theme.appBg))
            return
        }
        for (row, index) in screen.list.window(count: regions.count, visible: rect.h).enumerated() {
            let region = regions[index]
            let isMarked = screen.basket.contains(region)
            var trailing = screen.sizes[region].map(Fmt.bytes)
            if trailing == nil, region.hasChildren, region.pbfURL == nil {
                trailing = tn("%d region(s)", region.childIDs.count)
            }
            Widgets.row(
                s,
                rect: Rect(x: rect.x, y: rect.y + row, w: rect.w - 1, h: 1),
                y: rect.y + row,
                text: isSearch ? "\(region.name)  \(Glyph.dot) \(region.id)" : region.name,
                trailing: trailing,
                theme: theme,
                selected: index == screen.list.selected,
                dimmed: region.pbfURL == nil,
                leading: isMarked ? "\(Glyph.check) " : (region.hasChildren ? "\(Glyph.arrowRight) " : "  "),
                leadingColor: isMarked ? theme.picked : nil
            )
        }
        Widgets.scrollHint(
            s,
            rect: rect,
            offset: screen.list.offset,
            count: regions.count,
            visible: rect.h,
            theme: theme
        )
    }
}
