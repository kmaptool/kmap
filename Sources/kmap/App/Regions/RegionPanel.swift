import Foundation

@MainActor
struct RegionPanel {
    private static let labelWidth = 11
    private static let mostValueRows = 5

    let region: Region
    let sizes: ExtractSizes
    let theme: Theme
    let frame: Int

    func draw(into s: Surface, rect: Rect, _ index: RegionIndex) {
        let faint = Style(fg: theme.faint, bg: theme.appBg)
        let name = Style(fg: theme.strong, bg: theme.appBg, bold: true)
        s.text(rect.x, rect.y, truncate(region.name, to: rect.w), name)
        s.text(rect.x, rect.y + 1, truncate(region.id, to: rect.w), faint)

        let room = rect.w - Self.labelWidth
        var y = rect.y + 3
        for (label, value, tone) in facts(index, room: room) {
            guard y < rect.maxY else { return }
            s.text(rect.x, y, label, faint, limit: Self.labelWidth)
            for row in wrapText(value, width: max(1, room)).prefix(Self.mostValueRows) where y < rect.maxY {
                s.text(rect.x + Self.labelWidth, y, row, Style(fg: tone, bg: theme.appBg))
                y += 1
            }
        }
    }

    private func facts(_ index: RegionIndex, room: Int) -> [(label: String, value: String, tone: Color)] {
        var out: [(label: String, value: String, tone: Color)] = []
        if let size = sizes[region] {
            out.append((t("extract"), Fmt.bytes(size), theme.text))
        } else if region.pbfURL != nil {
            let state = sizes.isProbing(region) ? t("checking %@", String(Widgets.spinner(frame))) : "—"
            out.append((t("extract"), state, theme.dim))
        } else {
            out.append((t("extract"), t("not downloadable"), theme.warn))
        }
        if region.hasChildren {
            out.append((t("contains"), tn("%d sub-region(s)", region.childIDs.count), theme.text))
        }
        if region.bbox.isValid {
            let whole = region.bbox.display, corners = region.bbox.corners
            let bounds = Text.cellWidth(whole) <= room ? whole : "\(corners.southWest)  →\n\(corners.northEast)"
            out.append((t("bounds"), bounds, theme.text))
            out.append((t("elevation"), tn("%d × 1° tile(s)", region.demTileCount), theme.text))
        }
        let cached = CachedExtract(url: Paths.cachedExtract(forRegion: region.id))
        if cached.exists { out.append((t("cached"), Fmt.bytes(cached.size), theme.ok)) }
        let codePage = RegionCodePage.suggested(for: region, in: index)
        if codePage != CodePage.westernEuropean {
            out.append((t("code page"), t("%d suggested", codePage), theme.warn))
        }
        return out
    }
}
