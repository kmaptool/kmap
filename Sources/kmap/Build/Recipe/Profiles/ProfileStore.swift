import Foundation

/// The profiles in the settings.
struct ProfileStore {
    private let store: SettingsStore

    init(_ store: SettingsStore) { self.store = store }

    var all: [BuildProfile] { store.settings.profiles.sorted(by: BuildProfile.precedes) }

    /// The last chosen one, or the first. There is always one.
    var current: BuildProfile {
        let settings = store.settings
        return settings.profiles.first { $0.id == settings.lastProfileID }
            ?? all.first ?? BuildProfile(name: BuildProfile.firstName)
    }

    /// The build form requires a profile. The id is the same in every run until the file is
    /// written.
    static func addFirstIfNone(to settings: inout Settings) {
        guard settings.profiles.isEmpty else { return }
        var choices = BuildChoices()
        choices.styleID = settings.defaultStyleID
        let profile = BuildProfile(id: BuildProfile.firstID, name: BuildProfile.firstName, choices: choices)
        settings.profiles = [profile]
        settings.lastProfileID = profile.id
    }

    func profile(_ id: String) -> BuildProfile? { store.settings.profiles.first { $0.id == id } }

    /// In any case of letters, but the exact name goes first.
    func profile(named name: String) -> BuildProfile? {
        let all = all
        return all.first { $0.name == name }
            ?? all.first { $0.name.compare(name, options: .caseInsensitive) == .orderedSame }
    }

    /// - Returns: false for a profile missing in the file.
    @discardableResult
    func use(_ id: String) -> Result<Bool, Error> {
        var isThere = false
        let saved = store.update { settings in
            isThere = settings.profiles.contains { $0.id == id }
            if isThere { settings.lastProfileID = id }
        }
        return saved.map { isThere }
    }

    /// The name is unique in the current file, not only in this copy.
    @discardableResult
    func add(named name: String, choices: BuildChoices = BuildChoices()) -> BuildProfile {
        var profile = BuildProfile(name: name, choices: choices)
        store.update {
            profile.name = Self.uniqueName(name, among: $0.profiles)
            $0.profiles.append(profile)
        }
        return profile
    }

    /// Changes only the edited choices. Adds the profile where the file has none with its id.
    @discardableResult
    func save(_ edit: ChoicesEdit, of profile: BuildProfile) -> Result<Void, Error> {
        store.update {
            if let at = $0.profiles.firstIndex(where: { $0.id == profile.id }) {
                $0.profiles[at].choices = edit.applied(to: $0.profiles[at].choices)
            } else {
                let name = Self.uniqueName(profile.name, among: $0.profiles)
                $0.profiles.append(BuildProfile(id: profile.id, name: name, choices: edit.new))
            }
        }
    }

    /// Changes the profile in the current file. Nil where it is missing there.
    func change(_ id: String, _ change: (inout BuildProfile, Settings) -> Void) -> BuildProfile? {
        var changed: BuildProfile?
        store.update {
            guard let at = $0.profiles.firstIndex(where: { $0.id == id }) else { return }
            var profile = $0.profiles[at]
            change(&profile, $0)
            $0.profiles[at] = profile
            changed = profile
        }
        return changed
    }

    /// A blank name is ignored.
    func rename(_ id: String, to name: String) {
        guard !name.trimmingCharacters(in: .whitespaces).isEmpty else { return }
        store.update {
            guard let at = $0.profiles.firstIndex(where: { $0.id == id }) else { return }
            $0.profiles[at].name = Self.uniqueName(name, among: $0.profiles, ignoring: id)
        }
    }

    /// The last profile is kept: the build form requires one.
    @discardableResult
    func delete(_ id: String) -> Bool {
        func canBeDeleted(from settings: Settings) -> Bool {
            settings.profiles.count > 1 && settings.profiles.contains { $0.id == id }
        }
        guard canBeDeleted(from: store.settings) else { return false }
        // Checked again in the update, which works on the current file, not on this copy.
        var deleted = false
        store.update {
            guard canBeDeleted(from: $0) else { return }
            $0.profiles.removeAll { $0.id == id }
            if $0.lastProfileID == id { $0.lastProfileID = $0.profiles.first?.id ?? "" }
            deleted = true
        }
        return deleted
    }

    /// With a number where another profile has the name.
    func uniqueName(_ wanted: String) -> String { Self.uniqueName(wanted, among: store.settings.profiles) }

    private static func uniqueName(
        _ wanted: String,
        among profiles: [BuildProfile],
        ignoring id: String? = nil
    ) -> String {
        let trimmed = wanted.trimmingCharacters(in: .whitespaces)
        let taken = profiles.filter { $0.id != id }.map(\.name)
        return FreeName.of(trimmed.isEmpty ? BuildProfile.firstName : trimmed, among: taken)
    }
}
