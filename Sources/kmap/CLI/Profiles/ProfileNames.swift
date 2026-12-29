struct ProfileNames {
    let store: SettingsStore

    static func notFound(_ name: String) -> String { "profile not found: \"\(name)\" — see `kmap profiles`" }

    /// - Parameter owner: its own name in another case is no clash.
    func refusal(ofNew name: String, for owner: BuildProfile? = nil) -> String? {
        if name.isEmpty { return "the profile name is blank" }
        // It would look like a flag.
        if name.hasPrefix("--") { return "a profile name cannot start with --" }
        guard let other = ProfileStore(store).profile(named: name), other.id != owner?.id else { return nil }
        return "profile \"\(name)\" already exists"
    }
}
