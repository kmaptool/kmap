import Foundation

/// The settings with a list of values.
@MainActor
struct SettingsOptions {
    /// In GB. 0 is a share of the memory.
    static let heaps = [0, 2, 4, 6, 8, 12, 16, 20, 24, 32, 48, 64]
    static let nodes = [800_000, 1_200_000, 1_600_000, 2_000_000, 2_400_000]
    private static let connections = 1...PartFiles.maxParts

    let store: SettingsStore

    private var settings: Settings { store.settings }

    private var heaps: [Int] { Self.with(settings.javaHeapGB, Self.heaps) }

    private var nodes: [Int] { Self.with(settings.maxNodesPerTile, Self.nodes) }

    /// - Returns: nil for a setting without a list.
    func picker(for field: SettingsField) -> SettingsPicker? {
        let labels: [String]
        let at: Int?
        switch field {
        case .uiLanguage:
            labels = Lang.allCases.map(\.nativeName)
            at = Lang.allCases.firstIndex(of: L10n.current)
        case .connections:
            labels = Self.connections.map(String.init)
            at = clamp(settings.downloadConnections, to: Self.connections) - Self.connections.lowerBound
        case .toolchainUpdates:
            labels = ToolchainUpdates.allCases.map(\.title)
            at = ToolchainUpdates.allCases.firstIndex(of: settings.toolchainUpdates)
        case .heap:
            labels = heaps.map(heapLabel)
            at = heaps.firstIndex(of: settings.javaHeapGB)
        case .maxNodes:
            labels = nodes.map(nodesLabel)
            at = nodes.firstIndex(of: settings.maxNodesPerTile)
        case .keepWork:
            labels = [t("off"), t("on")]
            at = settings.keepWorkFiles ? 1 : 0
        case .output, .work, .mkgmapJar, .javaBinary, .clearCache, .clearElevation: return nil
        }
        return SettingsPicker(field: field, labels: labels, at: at ?? 0)
    }

    func choose(_ index: Int, of field: SettingsField) -> Notice {
        var notice = Notice()
        if field == .uiLanguage {
            guard let language = Lang.allCases[safe: index] else { return notice }
            switch L10n.use(language, in: store) {
            case .success: notice.say(t("saved"))
            case .failure(let error): notice.sayUnsaved(error)
            }
            return notice
        }
        // By the values on screen, as those of the file may have changed.
        let heap = heaps[safe: index], nodes = nodes[safe: index]
        let saved = store.update { settings in
            switch field {
            case .connections:
                settings.downloadConnections = clamp(Self.connections.lowerBound + index, to: Self.connections)
            case .toolchainUpdates:
                settings.toolchainUpdates = ToolchainUpdates.allCases[safe: index] ?? settings.toolchainUpdates
            case .heap: settings.javaHeapGB = heap ?? settings.javaHeapGB
            case .maxNodes: settings.maxNodesPerTile = nodes ?? settings.maxNodesPerTile
            case .keepWork: settings.keepWorkFiles = index == 1
            default: break
            }
        }
        if case .failure(let error) = saved { notice.sayUnsaved(error) }
        return notice
    }

    /// The next or the previous value. Lists of 2 values and the languages wrap round.
    func step(_ field: SettingsField, by delta: Int) -> Notice {
        guard let picker = picker(for: field) else { return Notice() }
        let count = picker.labels.count
        let isRound = field == .uiLanguage || field == .keepWork
        let wanted = picker.at + delta
        return choose(isRound ? (wanted + count) % count : clamp(wanted, to: 0...count - 1), of: field)
    }

    func heapLabel(_ size: Int) -> String {
        size == 0 ? t("auto (%d GB)", settings.resolvedHeapGB) : "\(size) GB"
    }

    func nodesLabel(_ count: Int) -> String { "\(count / 1000)k" }

    private func clamp(_ value: Int, to range: ClosedRange<Int>) -> Int {
        min(range.upperBound, max(range.lowerBound, value))
    }

    /// The stored value may be unlisted.
    private static func with(_ stored: Int, _ values: [Int]) -> [Int] {
        values.contains(stored) ? values : (values + [stored]).sorted()
    }
}
