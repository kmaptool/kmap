import Foundation

struct ProfileChange {
    let flags: CLIFlags
    let settings: Settings

    /// Returns the refusals. `choices` change only where there are none.
    func apply(to choices: inout BuildChoices) -> [String] {
        var asked = BuildOptions(flags)
        var changed = choices
        refuseStrangers(&asked)
        ChoiceFlags(settings: settings, catalog: StyleCatalog()).apply(&asked, to: &changed)
        if asked.refused.isEmpty { choices = changed }
        return asked.refused
    }

    private func refuseStrangers(_ asked: inout BuildOptions) {
        // Loose words are most likely the rest of an unquoted map name.
        if flags.value("map-name") != nil, !flags.positionals.isEmpty {
            asked.refused.append(BuildArguments.mapNameHint)
        } else {
            asked.refused += flags.positionals.map { "unexpected argument for kmap profiles: \($0)" }
        }
        for name in flags.names.subtracting(BuildOptionNames.profile).sorted() {
            asked.refused.append(
                BuildOptionNames.perRun.contains(name)
                    ? "--\(name) belongs to one build, not to a profile"
                    : BuildArguments.unknownOption(name, of: "profiles")
            )
        }
    }
}
