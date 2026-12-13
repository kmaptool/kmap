enum BuildOptionNames {
    static let switches: Set<String> = {
        let paired = [
            "contours", "dem", "summits", "route", "repair-ends", "index", "word-index",
            "house-numbers", "sea", "custom-pois"
        ]
        return Set(paired + paired.map { "no-" + $0 } + ["lean-index", "keep-work"])
    }()

    static let profile: Set<String> = switches.subtracting(["keep-work"]).union([
        "style", "interval", "sources", "levels", "labels", "code-page",
        "zoom-plan", "descriptions", "theme", "hide", "split", "parts", "format",
        "overlap", "land-overlap", "map-name"
    ])

    static let perRun: Set<String> = [
        "profile", "out", "work", "keep-work", "heap", "connections", "memory",
        "max-nodes", "family-id", "repair-radius"
    ]

    /// The value is optional, so the next word is not taken for it.
    static let valuedOnlyAfterEquals: Set<String> = ["descriptions"]

    static let valued: Set<String> =
        profile.union(perRun)
        .subtracting(switches).subtracting(valuedOnlyAfterEquals)

    /// `--hide=` hides nothing, `--map-name=` is the default name.
    static let emptyAllowed: Set<String> = ["hide", "map-name"]

    static func unknown(in flags: CLIFlags) -> [String] {
        flags.names.subtracting(profile).subtracting(perRun).sorted()
    }
}
