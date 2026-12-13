import Foundation

extension SettingsStore {
    /// Latin names first, then Cyrillic.
    var profiles: [BuildProfile] {
        settings.profiles.sorted(by: BuildProfile.precedes)
    }

    /// The one last chosen, or the first. `ensureProfile` guarantees that one exists.
    var currentProfile: BuildProfile {
        if let chosen = settings.profiles.first(where: { $0.id == settings.lastProfileID }) {
            return chosen
        }
        return profiles.first ?? BuildProfile(name: BuildProfile.firstName)
    }

    func profile(_ id: String) -> BuildProfile? {
        settings.profiles.first { $0.id == id }
    }

    func profile(named name: String) -> BuildProfile? {
        profiles.first { $0.name == name }
            ?? profiles.first { $0.name.compare(name, options: .caseInsensitive) == .orderedSame }
    }

    func useProfile(_ id: String) {
        guard settings.lastProfileID != id else { return }
        update { $0.lastProfileID = id }
    }

    /// The update checks the current file again: 2 first runs at once would overwrite each other.
    func ensureProfile() {
        guard settings.profiles.isEmpty else { return }
        // `update` adds a profile to any file without one.
        update { _ in }
    }

    static func addFirstProfile(to settings: inout Settings) {
        var choices = BuildChoices()
        choices.styleID = settings.defaultStyleID
        let profile = BuildProfile(name: BuildProfile.firstName, choices: choices)
        settings.profiles = [profile]
        settings.lastProfileID = profile.id
    }

    /// The name is unique in the current file, not only in this copy.
    @discardableResult
    func addProfile(named name: String, choices: BuildChoices = BuildChoices()) -> BuildProfile {
        var profile = BuildProfile(name: name, choices: choices)
        update {
            profile.name = Self.uniqueProfileName(name, among: $0.profiles)
            $0.profiles.append(profile)
        }
        return profile
    }

    /// Adds the profile where its id is gone from the file.
    @discardableResult
    func saveProfile(_ profile: BuildProfile) -> Result<Void, Error> {
        update {
            if let at = $0.profiles.firstIndex(where: { $0.id == profile.id }) {
                $0.profiles[at] = profile
            } else {
                $0.profiles.append(profile)
            }
        }
    }

    /// Changes the profile as the file holds it now. Returns nil where it is gone from the file.
    func changeProfile(_ id: String, _ change: (inout BuildProfile, Settings) -> Void) -> BuildProfile? {
        var changed: BuildProfile?
        update {
            guard let at = $0.profiles.firstIndex(where: { $0.id == id }) else { return }
            var profile = $0.profiles[at]
            change(&profile, $0)
            $0.profiles[at] = profile
            changed = profile
        }
        return changed
    }

    func renameProfile(_ id: String, to name: String) {
        let trimmed = name.trimmingCharacters(in: .whitespaces)
        guard !trimmed.isEmpty else { return }
        update {
            guard let at = $0.profiles.firstIndex(where: { $0.id == id }) else { return }
            $0.profiles[at].name = Self.uniqueProfileName(trimmed, among: $0.profiles, ignoring: id)
        }
    }

    /// The last profile is kept: the build form requires one.
    @discardableResult
    func deleteProfile(_ id: String) -> Bool {
        guard settings.profiles.count > 1, settings.profiles.contains(where: { $0.id == id }) else { return false }
        // By id inside the update, which works on the current file, not on this copy.
        var deleted = false
        update {
            guard $0.profiles.count > 1, $0.profiles.contains(where: { $0.id == id }) else { return }
            $0.profiles.removeAll { $0.id == id }
            if $0.lastProfileID == id { $0.lastProfileID = $0.profiles.first?.id ?? "" }
            deleted = true
        }
        return deleted
    }

    /// A taken name is followed by the first free number. Profiles are identified by id, so a
    /// duplicate is valid, only ambiguous in a list.
    func uniqueProfileName(_ wanted: String, ignoring id: String? = nil) -> String {
        Self.uniqueProfileName(wanted, among: settings.profiles, ignoring: id)
    }

    static func uniqueProfileName(
        _ wanted: String,
        among profiles: [BuildProfile],
        ignoring id: String? = nil
    ) -> String {
        let trimmed = wanted.trimmingCharacters(in: .whitespaces)
        let base = trimmed.isEmpty ? BuildProfile.firstName : trimmed
        let taken = Set(
            profiles.filter { $0.id != id }
                .map { $0.name.lowercased() }
        )
        guard taken.contains(base.lowercased()) else { return base }
        var n = 2
        while taken.contains("\(base.lowercased()) \(n)") { n += 1 }
        return "\(base) \(n)"
    }
}
