import Foundation

/// The uses of a style: the default and the profiles.
@MainActor
struct StyleUse {
    let isDefault: Bool
    let profiles: Int

    var isEmpty: Bool { !isDefault && profiles == 0 }

    init(of style: MapStyle, in settings: Settings) {
        isDefault = StyleCatalog.isID(settings.defaultStyleID, of: style)
        profiles = settings.profiles.count { StyleCatalog.isID($0.choices.styleID, of: style) }
    }

    static func move(from style: MapStyle, to id: String, in store: SettingsStore) {
        store.update { settings in
            if StyleCatalog.isID(settings.defaultStyleID, of: style) { settings.defaultStyleID = id }
            for at in settings.profiles.indices
            where StyleCatalog.isID(settings.profiles[at].choices.styleID, of: style) {
                settings.profiles[at].choices.styleID = id
            }
        }
    }
}
