import Foundation

/// The typed settings: folders and programs.
@MainActor
struct SettingsPath {
    let store: SettingsStore

    func text(of field: SettingsField) -> String {
        let settings = store.settings
        switch field {
        case .output: return settings.outputDirectory
        case .work: return settings.workDirectory
        case .mkgmapJar: return settings.mkgmapJar
        case .javaBinary: return settings.javaBinary
        default: return ""
        }
    }

    func save(_ text: String, as field: SettingsField) -> Notice {
        var notice = Notice()
        let path = text.trimmingCharacters(in: .whitespaces)
        // A relative one depends on the current folder.
        if field == .output || field == .work, !path.isEmpty, !PathText.isFull(path) {
            notice.say(t("%@ is not a full path — start it at the root or with ~/", path), error: true)
            return notice
        }
        let saved = store.update { settings in
            switch field {
            case .output: if !path.isEmpty { settings.outputDirectory = path }
            case .work: settings.workDirectory = path.isEmpty ? Paths.work.path : path
            case .mkgmapJar: settings.mkgmapJar = path
            case .javaBinary: settings.javaBinary = path
            default: break
            }
        }
        switch saved {
        case .success: notice.say(t("saved"))
        case .failure(let error): notice.sayUnsaved(error)
        }
        return notice
    }
}
