struct ProfilesAnswer {
    private static let nameColumnLimit = 30

    let store: SettingsStore

    func give() -> Int32 {
        let profiles = ProfileStore(store).all
        let current = ProfileStore(store).current.id
        let width = min(Self.nameColumnLimit, profiles.map(\.name.count).max() ?? 0)
        for profile in profiles {
            CLILog.line(
                profile.id == current ? "\(profile.name.padded(to: width))  (open in the interface)" : profile.name
            )
            CLILog.line("".padded(to: width + 2) + ProfileText.line(profile.choices))
        }
        CLILog.line("\n\(profiles.count) profile(s). Build with: kmap build … --profile=<name>")
        CLILog.line("Optional: a build without --profile uses only the options given on the command line.")
        CLIOutput.result(["profiles": .array(profiles.map { ProfileData.of($0, store: store) })])
        return 0
    }
}
