import Foundation

/// As often as set in Settings. With an unreachable mirror the build keeps the pack it has.
struct DataPackCheck: BuildStep {
    let context: BuildContext
    let packs: [DataPack]
    var news: @Sendable (DataPack) async throws -> DataPackNews? = { try await DataPackMirror.news(of: $0) }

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
            guard !cadence.stillGood(checked: settings.settings.dataChecked[pack.id.rawValue]) else {
                log.append("\(pack.what) was checked recently — asking again \(cadence.title)")
                continue
            }
            board.detail(.preflight, t("checking for newer data"))
            do {
                if let found = try await news(pack) {
                    updates.append(DataPackUpdate(pack: pack, news: found))
                    log.append("\(pack.what): a newer pack was published — \(found.describedShortly)")
                    // Checked by every build until it is installed.
                    continue
                }
                log.append("\(pack.what): nothing newer found")
            } catch {
                if Task.isCancelled || control.isCancelled { break }
                log.append("\(pack.what): update check failed, the copy on disk is used — \(ErrorWords.of(error))")
            }
            // Also where the server is down: it would hold up every build.
            asked[pack.id.rawValue] = Date()
        }
        guard !asked.isEmpty else { return updates }
        settings.update { stored in
            for (id, when) in asked { stored.dataChecked[id] = when }
        }
        return updates
    }
}
