import Foundation

struct ProfilesCommand: CLICommand {
    private static let labelColumn = 15
    private static let usages = [
        "show": "<name>", "new": "<name> [build options]", "set": "<name> [build options]",
        "copy": "<name> <new-name>", "rename": "<name> <new-name>", "delete": "<name>", "use": "<name>"
    ]
    private static let withOptions: Set<String> = ["new", "set"]

    let arguments: [String]
    private let store = SettingsStore()

    init(arguments: [String]) {
        self.arguments = arguments
    }

    var readsSettings: Bool { true }

    private var names: ProfileNames { ProfileNames(store: store) }

    func run() -> Int32 {
        guard let verb = arguments.first, !verb.hasPrefix("--") else {
            return CLIFlags(arguments).refusal("profiles") ?? ProfilesAnswer(store: store).give()
        }
        guard let usage = Self.usages[verb] else {
            return CLIOutput.refuse(
                "unknown command for kmap profiles: \(verb) — one of: show, new, set, copy,"
                    + " rename, delete, use; `kmap profiles` alone lists the profiles"
            )
        }
        let rest = Array(arguments.dropFirst()), taken = verb == "copy" || verb == "rename" ? 2 : 1
        if !Self.withOptions.contains(verb),
            let refused = CLIFlags(rest).refusal("profiles \(verb)", positionals: taken)
        {
            return refused
        }
        guard rest.prefix(while: { !$0.hasPrefix("--") }).count >= taken else {
            return CLIOutput.refuse("usage: kmap profiles \(verb) \(usage)")
        }
        if verb == "new" { return new(rest[0], options(rest)) }
        guard let profile = ProfileStore(store).profile(named: rest[0]) else {
            return CLIOutput.refuse(ProfileNames.notFound(rest[0]))
        }
        switch verb {
        case "set": return set(profile, options(rest))
        case "copy": return copy(profile, to: rest[1])
        case "rename": return rename(profile, to: rest[1])
        case "delete": return delete(profile)
        case "use": return use(profile)
        default: return show(profile)
        }
    }

    private func show(_ profile: BuildProfile) -> Int32 {
        for (label, value) in ProfileText.rows(profile, store: store) {
            CLILog.line(label.padded(to: Self.labelColumn) + value)
        }
        return answer(with: profile)
    }

    private func new(_ given: String, _ flags: CLIFlags) -> Int32 {
        let name = given.trimmingCharacters(in: .whitespaces)
        guard ProfileStore(store).profile(named: name) == nil else {
            return CLIOutput.refuse(
                "profile \"\(name)\" already exists — `kmap profiles set` changes it,"
                    + " `kmap profiles copy` makes another from it"
            )
        }
        if let refusal = names.refusal(ofNew: name) { return CLIOutput.refuse(refusal) }
        var choices = BuildChoices()
        choices.styleID = store.settings.defaultStyleID
        let refused = ProfileChange(flags: flags, settings: store.settings).apply(to: &choices)
        guard refused.isEmpty else { return CLIOutput.refuse(refused) }
        let made = ProfileStore(store).add(named: name, choices: choices)
        return unsaved() ?? answer(with: made, saying: "\(made.name): \(ProfileText.line(made.choices))")
    }

    private func set(_ profile: BuildProfile, _ flags: CLIFlags) -> Int32 {
        guard !flags.names.isEmpty || !flags.positionals.isEmpty else {
            return CLIOutput.refuse(
                "nothing to change — `kmap profiles set` has the same build options"
                    + " as `kmap build`, e.g. --interval=25 --no-dem"
            )
        }
        var choices = profile.choices
        var refused = ProfileChange(flags: flags, settings: store.settings).apply(to: &choices)
        guard refused.isEmpty else { return CLIOutput.refuse(refused) }
        // Another kmap may have changed the profile since: the options are applied to its current
        // state.
        let changed = ProfileStore(store).change(profile.id) { now, settings in
            refused = ProfileChange(flags: flags, settings: settings).apply(to: &now.choices)
        }
        guard let changed else { return CLIOutput.refuse(ProfileNames.notFound(profile.name)) }
        guard refused.isEmpty else { return CLIOutput.refuse(refused) }
        return unsaved() ?? answer(with: changed, saying: "\(changed.name): \(ProfileText.line(changed.choices))")
    }

    private func copy(_ source: BuildProfile, to new: String) -> Int32 {
        let name = new.trimmingCharacters(in: .whitespaces)
        if let refusal = names.refusal(ofNew: name) { return CLIOutput.refuse(refusal) }
        let made = ProfileStore(store).add(named: name, choices: source.choices)
        return unsaved() ?? answer(with: made, saying: "\(source.name) → \(made.name)")
    }

    private func rename(_ profile: BuildProfile, to new: String) -> Int32 {
        let name = new.trimmingCharacters(in: .whitespaces)
        if let refusal = names.refusal(ofNew: name, for: profile) { return CLIOutput.refuse(refusal) }
        ProfileStore(store).rename(profile.id, to: name)
        guard let renamed = ProfileStore(store).profile(profile.id) else {
            return CLIOutput.refuse(ProfileNames.notFound(profile.name))
        }
        return unsaved() ?? answer(with: renamed, saying: "\(profile.name) → \(renamed.name)")
    }

    private func delete(_ profile: BuildProfile) -> Int32 {
        guard ProfileStore(store).delete(profile.id) else {
            // Another kmap deleted it first.
            if ProfileStore(store).profile(profile.id) == nil {
                return CLIOutput.refuse(ProfileNames.notFound(profile.name))
            }
            return CLIOutput.refuse(
                "\"\(profile.name)\" is the last profile — the build form needs one, so"
                    + " make another before deleting it"
            )
        }
        if let unsaved = unsaved() { return unsaved }
        CLILog.line("deleted \(profile.name)")
        CLIOutput.result(["deleted": .string(profile.name)])
        return 0
    }

    private func use(_ profile: BuildProfile) -> Int32 {
        if case .success(false) = ProfileStore(store).use(profile.id) {
            return CLIOutput.refuse(ProfileNames.notFound(profile.name))
        }
        return unsaved()
            ?? answer(with: profile, saying: "\(profile.name) is now the profile selected when the interface starts")
    }

    private func options(_ arguments: [String]) -> CLIFlags {
        CLIFlags(Array(arguments.dropFirst()), valued: BuildOptionNames.valued)
    }

    private func answer(with profile: BuildProfile, saying line: String? = nil) -> Int32 {
        if let line { CLILog.line(line) }
        CLIOutput.result(["profile": ProfileData.of(profile, store: store)])
        return 0
    }

    private func unsaved() -> Int32? {
        store.saveFailure.map { CLIOutput.failure("could not save the profiles: \(ErrorWords.of($0))") }
    }
}
