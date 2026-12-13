/// Refusals of a `kmap build` line without exactly 1 region.
enum BuildArguments {
    static let mapNameHint = "a map name with spaces is written in quotes, as --map-name=\"Lorem Ipsum Map\""

    static func unknownOption(_ name: String, of command: String = "build") -> String {
        "unknown option for kmap \(command): --\(name)"
    }

    static func refusal(of flags: CLIFlags, in arguments: [String]) -> String? {
        guard flags.positionals.count != 1 else { return nil }
        guard let second = flags.positionals.dropFirst().first else { return BuildRegions.noneNamed }
        // The value of an unknown option would pass for a region.
        let unknown = BuildOptionNames.unknown(in: flags)
        guard unknown.isEmpty else { return unknown.map { unknownOption($0) }.joined(separator: "; ") }
        return valueAfterSpace(of: flags, in: arguments)
            ?? unquotedMapName(in: arguments, flags)
            ?? "unexpected argument for kmap build: \(second)"
            + " — several regions are joined with +, e.g. austria+germany"
    }

    /// `--descriptions phone`.
    private static func valueAfterSpace(of flags: CLIFlags, in arguments: [String]) -> String? {
        for (at, word) in arguments.enumerated().dropFirst() where flags.positionals.contains(word) {
            let before = arguments[at - 1]
            if BuildOptionNames.valuedOnlyAfterEquals.contains(where: { "--" + $0 == before }) {
                return "unexpected argument for kmap build: \(word) — the value of \(before) is written after =,"
                    + " as \(before)=\(word); several regions are joined with +"
            }
        }
        return nil
    }

    /// `--map-name My map`.
    private static func unquotedMapName(in arguments: [String], _ flags: CLIFlags) -> String? {
        for (at, word) in arguments.enumerated().dropFirst() where flags.positionals.contains(word) {
            var back = at - 1
            while back > 0, flags.positionals.contains(arguments[back]) { back -= 1 }
            if arguments[back].hasPrefix("--map-name=") || (back > 0 && arguments[back - 1] == "--map-name") {
                return mapNameHint + "; several regions are joined with +"
            }
        }
        return nil
    }
}
