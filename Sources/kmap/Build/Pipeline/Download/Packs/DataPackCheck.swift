import Foundation

/// As often as Settings says. An unreachable mirror leaves the build the pack it has.
struct DataPackCheck: BuildStep {
    let context: BuildContext
    let packs: [DataPack]

    func run() async -> [DataPackUpdate] {
        let installed = packs.filter(\.isInstalled)
        guard !installed.isEmpty else { return [] }
        let cadence = settings.settings.toolchainUpdates
        guard cadence != .never else {
            log.append("toolchain updates are off — the packs are used as they are")
            return []
        }
        var updates: [DataPackUpdate] = []
        var asked: [String: Date] = [:]
        for pack in installed where !Task.isCancelled && !control.isCancelled {
            guard !cadence.stillGood(checked: settings.settings.dataChecked[pack.id]) else {
                log.append("\(pack.what) was checked recently — asking again \(cadence.title)")
                continue
            }
            board.detail(.preflight, t("checking for newer data"))
            let news = await pack.newer()
            asked[pack.id] = Date()
            guard let news else {
                log.append("\(pack.what) is current")
                continue
            }
            updates.append(DataPackUpdate(pack: pack, news: news))
            log.append("\(pack.what): a newer pack was published — \(news.describedShortly)")
        }
        guard !asked.isEmpty else { return updates }
        settings.update { stored in
            for (id, when) in asked { stored.dataChecked[id] = when }
        }
        return updates
    }
}
