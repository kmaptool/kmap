import Foundation

/// `kmap hideable` lists what `--hide` can leave off the map; `--regenerate`, `--out` or
/// `--points` makes the catalogue again.
extension CLI {
    static func hideable(_ arguments: [String]) async -> Int32 {
        let flags = Flags(arguments, valued: ["out", "points"])
        if let refused = flags.refusal("hideable", knows: ["regenerate", "out", "points", "quiet"]) { return refused }
        if flags.has("regenerate") || flags.has("out") || flags.has("points") {
            return await interruptible { await regenerateHideable(flags) }
        }
        // `--quiet` is for regenerating.
        if flags.has("quiet") { return CLIOutput.refuse("--quiet goes with --regenerate") }
        return listHideable(matching: flags.positionals.joined(separator: " "))
    }

    static func listHideable(matching filter: String) -> Int32 {
        let wanted = filter.lowercased()
        var category = ""
        var listed: [JSONValue] = []
        // The ids come out of a style.
        let idColumn = HideableFeatures.all.map(\.id.count).max() ?? 0
        for feature in HideableFeatures.all where matches(feature, wanted) {
            if feature.category != category {
                category = feature.category
                CLILog.line("\n\(feature.localizedCategory)")
            }
            let id = feature.id + String(repeating: " ", count: max(0, idColumn - feature.id.count))
            CLILog.line("  \(id)  \(feature.localizedName)")
            listed.append([
                "id": .string(feature.id), "name": .string(feature.name),
                "category": .string(feature.category),
                "note": .string(feature.note)
            ])
        }
        CLILog.line("\n\(HideableFeatures.all.count) hideable feature(s). Use with: kmap build … --hide=a,b")
        CLIOutput.result([
            "features": .array(listed),
            "total": .int(HideableFeatures.all.count)
        ])
        return 0
    }

    private static func matches(_ feature: HideableFeature, _ wanted: String) -> Bool {
        wanted.isEmpty
            || feature.name.lowercased().contains(wanted)
            || feature.localizedName.lowercased().contains(wanted)
            || feature.id.lowercased().contains(wanted)
            || feature.category.lowercased().contains(wanted)
            || feature.localizedCategory.lowercased().contains(wanted)
    }
}
