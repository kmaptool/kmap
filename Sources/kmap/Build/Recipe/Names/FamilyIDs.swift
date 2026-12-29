/// The family ids of the maps, kept in the settings, so that a new build has the id of the earlier one.
struct FamilyIDs {
    private let store: SettingsStore

    init(_ store: SettingsStore) { self.store = store }

    /// Of a map by its regions, in any order.
    static func key(for regions: [Region]) -> String {
        regions.map(\.id).sorted().joined(separator: "+")
    }

    /// Given at the first use.
    func id(for key: String) -> Int {
        if let known = Self.known(key, in: store.settings) { return known }
        // Chosen in the update, from the ids given by all runs so far.
        var chosen = 0
        store.update { settings in
            if let known = Self.known(key, in: settings) {
                chosen = known
                return
            }
            // One given before it was reserved.
            if let reserved = settings.familyIDs[key] { settings.movedFamilyIDs[key] = reserved }
            chosen = FamilyID.next(after: Array(settings.familyIDs.values))
            settings.familyIDs[key] = chosen
        }
        return chosen
    }

    /// The id that `id(for:)` would return. Nothing is saved, for a form before the build.
    func preview(for key: String) -> Int {
        let settings = store.settings
        return Self.known(key, in: settings) ?? FamilyID.next(after: Array(settings.familyIDs.values))
    }

    /// The reserved id that the map had before, if no build has reported the change yet.
    func moved(for key: String) -> Int? { store.settings.movedFamilyIDs[key] }

    private static func known(_ key: String, in settings: Settings) -> Int? {
        settings.familyIDs[key].flatMap { FamilyID.reserved.contains($0) ? nil : $0 }
    }
}
