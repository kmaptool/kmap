import Foundation

/// The settings drawn: a row per field with its help under it, and the open list.
@MainActor
struct SettingsView {
    private static let helpIndent = 20

    let screen: SettingsScreen

    func render(into s: Surface, rect: Rect, ctx: AppContext) {
        let theme = ctx.theme
        let fields = SettingsField.allCases
        // 2 rows per field, and the last row for the message. On a short terminal the window
        // follows the selected field.
        let visible = max(1, (rect.h - 1) / 2)
        let rowsRect = Widgets.rowsBeside(scrollBarOf: rect, count: fields.count, visible: visible)
        screen.pickerRow = nil

        var y = rect.y
        for i in screen.list.window(count: fields.count, visible: visible) {
            let field = fields[i]
            guard y + 1 < rect.maxY else { break }
            Widgets.field(
                s,
                rect: rowsRect,
                y: y,
                label: field.label,
                value: value(for: field, ctx),
                theme: theme,
                labelWidth: Layout.fieldLabel,
                selected: i == screen.list.selected
            )
            if field == screen.picking?.field { screen.pickerRow = y }
            y += 1
            s.text(
                rect.x + Self.helpIndent,
                y,
                field.help,
                Style(fg: theme.faint, bg: theme.appBg),
                limit: max(0, rowsRect.w - Self.helpIndent)
            )
            y += 1
        }

        // 2 rows per field: the bar is as tall as the fields shown.
        Widgets.scrollHint(
            s,
            rect: rect,
            offset: screen.list.offset,
            count: fields.count,
            visible: visible,
            theme: theme,
            rowHeight: 2
        )
        if let message = screen.message, y < rect.maxY {
            s.text(
                rect.x + 2,
                y,
                message,
                Style(fg: screen.messageIsError ? theme.danger : theme.ok, bg: theme.appBg),
                limit: max(0, rect.w - 2)
            )
        }
    }

    func renderOverlay(into s: Surface, rect: Rect, ctx: AppContext) {
        screen.asking?.render(into: s, rect: rect, theme: ctx.theme)
        guard let open = screen.picking, let row = screen.pickerRow else { return }
        Widgets.optionList(
            s,
            within: rect,
            anchorRow: row,
            options: open.labels,
            at: open.at,
            theme: ctx.theme,
            indent: Self.helpIndent
        )
    }

    private func value(for field: SettingsField, _ ctx: AppContext) -> String {
        if screen.editing == field {
            return screen.draft + "▏"
        }
        let settings = ctx.settings.settings
        switch field {
        case .uiLanguage: return L10n.current.nativeName
        case .output: return Paths.display(settings.outputURL)
        case .work: return Paths.display(settings.workURL)
        case .connections: return "\(settings.downloadConnections)"
        case .toolchainUpdates: return settings.toolchainUpdates.title
        case .heap:
            return settings.javaHeapGB == 0
                ? t("auto (%d GB)", settings.resolvedHeapGB) : "\(settings.javaHeapGB) GB"
        case .maxNodes: return "\(settings.maxNodesPerTile / 1000)k"
        case .keepWork: return settings.keepWorkFiles ? t("on") : t("off")
        case .mkgmapJar:
            guard settings.mkgmapJar.isEmpty else { return settings.mkgmapJar }
            return ctx.toolchain.findMkgmap().map { Paths.display($0.url) } ?? t("not found")
        case .javaBinary:
            guard settings.javaBinary.isEmpty else { return settings.javaBinary }
            return ctx.toolchain.findJava()?.path ?? t("not found")
        case .clearCache:
            let overview = ctx.overview
            guard overview.cachedAny else { return t("empty") }
            return tn("%d extract(s)", overview.cachedExtracts)
                + " · \(Fmt.bytes(overview.cachedBytes)) — " + t("⏎ to clear")
        case .clearElevation:
            let cache = ctx.overview.elevation
            guard cache.any else { return t("empty") }
            let sources = cache.sources.isEmpty ? "" : " · " + cache.sources.joined(separator: " ")
            return tn("%d tile(s)", cache.tiles) + " · \(Fmt.bytes(cache.bytes))" + sources + " — " + t("⏎ to clear")
        }
    }
}
