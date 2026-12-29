import Foundation

enum StartingChoices {
    static let bare: BuildChoices = {
        var choices = BuildChoices()
        choices.styleID = "plain"
        choices.contours = false
        choices.demLayer = false
        // No effect without --dem.
        choices.fixSummits = true
        choices.routable = false
        choices.searchIndex = false
        choices.splitNameIndex = false
        choices.houseNumbers = false
        choices.generateSea = false
        return choices
    }()

    static func of(profile name: String?, in store: SettingsStore) -> BuildChoices? {
        guard let name else { return bare }
        return ProfileStore(store).profile(named: name)?.choices
    }
}
