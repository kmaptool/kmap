import Foundation

@MainActor
struct SettingsValue {
    let ctx: AppContext

    private var settings: Settings { ctx.settings.settings }

    func text(_ field: SettingsField) -> String {
        let options = SettingsOptions(store: ctx.settings)
        switch field {
        case .uiLanguage: return L10n.current.nativeName
        case .output: return PathText.display(settings.outputURL)
        case .work: return PathText.display(settings.workURL)
        case .connections: return "\(settings.downloadConnections)"
        case .toolchainUpdates: return settings.toolchainUpdates.title
        case .heap: return options.heapLabel(settings.javaHeapGB)
        case .maxNodes: return options.nodesLabel(settings.maxNodesPerTile)
        case .keepWork: return settings.keepWorkFiles ? t("on") : t("off")
        case .mkgmapJar:
            guard settings.mkgmapJar.isEmpty else { return settings.mkgmapJar }
            return found(.mkgmap)
        case .javaBinary:
            guard settings.javaBinary.isEmpty else { return settings.javaBinary }
            return found(.java)
        case .clearCache:
            let stored = ctx.storage.overview
            guard stored.cachedAny else { return t("empty") }
            return cache(tn("%d extract(s)", stored.cachedExtracts), Fmt.bytes(stored.cachedBytes))
        case .clearElevation:
            let stored = ctx.storage.overview.elevation
            guard stored.any else { return t("empty") }
            let sources = stored.sources.isEmpty ? "" : " · " + stored.sources.joined(separator: " ")
            return cache(tn("%d tile(s)", stored.tiles), Fmt.bytes(stored.bytes) + sources)
        }
    }

    /// By the background probe, as the search launches programs.
    private func found(_ id: ToolID) -> String {
        guard ctx.tools.isKnown, !ctx.tools.isOutOfDate else { return t("looking…") }
        return ctx.tools.list.first { $0.id == id }?.path ?? t("not found")
    }

    private func cache(_ files: String, _ size: String) -> String { files + " · " + size + " — " + t("⏎ to clear") }
}
