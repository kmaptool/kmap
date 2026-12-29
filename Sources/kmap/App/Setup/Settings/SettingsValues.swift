import Foundation

/// The values of the settings: shown, chosen from a list and saved.
@MainActor
struct SettingsValues {
    /// In GB; 0 derives it from the memory.
    static let heapChoices = [0, 2, 4, 6, 8, 12, 16, 20, 24, 32, 48, 64]
    static let nodeChoices = [800_000, 1_200_000, 1_600_000, 2_000_000, 2_400_000]
    private static let connectionRange = 1...PartFiles.maxParts

    let screen: SettingsScreen

    func currentText(_ field: SettingsField, _ ctx: AppContext) -> String {
        let s = ctx.settings.settings
        switch field {
        case .output: return s.outputDirectory
        case .work: return s.workDirectory
        case .mkgmapJar: return s.mkgmapJar
        case .javaBinary: return s.javaBinary
        default: return ""
        }
    }

    func commit(_ field: SettingsField, _ ctx: AppContext) {
        let value = screen.draft.trimmingCharacters(in: .whitespaces)
        // Relative, it would be another folder for a kmap started elsewhere.
        if field == .output || field == .work, !value.isEmpty, !PathText.isFull(value) {
            screen.refuse(t("%@ is not a full path — start it at the root or with ~", value))
            return
        }
        let saved = ctx.settings.update { settings in
            switch field {
            case .output: if !value.isEmpty { settings.outputDirectory = value }
            case .work: settings.workDirectory = value.isEmpty ? Paths.work.path : value
            case .mkgmapJar: settings.mkgmapJar = value
            case .javaBinary: settings.javaBinary = value
            default: break
            }
        }
        switch saved {
        case .success:
            screen.message = t("saved")
            // Otherwise the old ones are used until a restart.
            if field == .mkgmapJar || field == .javaBinary { ctx.refreshTools(force: true) }
        case .failure(let error): refuse(error)
        }
    }

    func dropdown(_ field: SettingsField, _ ctx: AppContext) -> (labels: [String], at: Int)? {
        let settings = ctx.settings.settings
        switch field {
        case .uiLanguage:
            return (Lang.allCases.map(\.nativeName), Lang.allCases.firstIndex(of: L10n.current) ?? 0)
        case .connections:
            let range = Self.connectionRange
            return (
                range.map { "\($0)" },
                max(0, min(range.count - 1, settings.downloadConnections - range.lowerBound))
            )
        case .toolchainUpdates:
            return (
                ToolchainUpdates.allCases.map(\.title),
                ToolchainUpdates.allCases.firstIndex(of: settings.toolchainUpdates) ?? 0
            )
        case .heap:
            let choices = choices(Self.heapChoices, with: settings.javaHeapGB)
            let labels = choices.map {
                $0 == 0 ? t("auto (%d GB)", settings.resolvedHeapGB) : "\($0) GB"
            }
            return (labels, choices.firstIndex(of: settings.javaHeapGB) ?? 0)
        case .maxNodes:
            let choices = choices(Self.nodeChoices, with: settings.maxNodesPerTile)
            return (choices.map { "\($0 / 1000)k" }, choices.firstIndex(of: settings.maxNodesPerTile) ?? 0)
        case .keepWork:
            return ([t("off"), t("on")], settings.keepWorkFiles ? 1 : 0)
        default:
            return nil
        }
    }

    func choose(_ field: SettingsField, at index: Int, _ ctx: AppContext) {
        screen.message = nil
        if field == .uiLanguage {
            if let language = Lang.allCases[safe: index] { use(language, ctx) }
            return
        }
        // Of the lists on the screen: the file may have another value by now.
        let shown = ctx.settings.settings
        let heap = choices(Self.heapChoices, with: shown.javaHeapGB)[safe: index]
        let nodes = choices(Self.nodeChoices, with: shown.maxNodesPerTile)[safe: index]
        let saved = ctx.settings.update { s in
            switch field {
            case .connections:
                let range = Self.connectionRange
                s.downloadConnections = max(range.lowerBound, min(range.upperBound, index + 1))
            case .toolchainUpdates:
                s.toolchainUpdates = ToolchainUpdates.allCases[safe: index] ?? .monthly
            case .heap: s.javaHeapGB = heap ?? s.javaHeapGB
            case .maxNodes: s.maxNodesPerTile = nodes ?? s.maxNodesPerTile
            case .keepWork: s.keepWorkFiles = index == 1
            default: break
            }
        }
        if case .failure(let error) = saved {
            refuse(error)
        }
    }

    func adjust(_ field: SettingsField?, by delta: Int, _ ctx: AppContext) {
        guard let field, let open = dropdown(field, ctx) else { return }
        let count = open.labels.count
        let wraps = field == .uiLanguage || field == .keepWork
        let at = wraps ? ((open.at + delta) % count + count) % count : max(0, min(count - 1, open.at + delta))
        choose(field, at: at, ctx)
    }

    private func use(_ language: Lang, _ ctx: AppContext) {
        switch L10n.use(language, in: ctx.settings) {
        case .success: screen.message = t("saved")
        case .failure(let error): refuse(error)
        }
    }

    private func refuse(_ error: Error) {
        screen.refuse(t("could not save the settings: %@", error.localizedDescription))
    }

    /// With the stored value, which may be of a hand edit or an older version.
    private func choices(_ list: [Int], with stored: Int) -> [Int] {
        list.contains(stored) ? list : (list + [stored]).sorted()
    }
}
