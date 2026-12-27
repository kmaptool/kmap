import Foundation

struct HideableCommand: CLICommand {
    let arguments: [String]
    var readsSettings: Bool { true }

    func run() async -> Int32 {
        let flags = CLIFlags(arguments, valued: ["out", "points"], switches: ["regenerate", "quiet"])
        if let refused = flags.refusal("hideable") { return refused }
        if flags.has("regenerate") || flags.has("out") || flags.has("points") {
            let regeneration = HideableRegeneration(
                points: flags.value("points").map { URL(fileURLWithPath: $0) },
                out: flags.value("out"),
                quiet: flags.has("quiet")
            )
            if let refused = flags.refusal("hideable --regenerate", positionals: 0) { return refused }
            if let refusal = OverwriteCheck.refusal(
                "hideable",
                writing: [regeneration.out.map { URL(fileURLWithPath: $0) }],
                reading: [regeneration.points].compactMap { $0 }
            ) {
                return CLIOutput.refuse(refusal)
            }
            return await Interrupts.cancelling { await regeneration.run() }
        }
        if flags.has("quiet") { return CLIOutput.refuse("--quiet is used only with --regenerate") }
        return list(matching: flags.positionals.joined(separator: " ").lowercased())
    }

    private func list(matching wanted: String) -> Int32 {
        var category = ""
        var listed: [JSONValue] = []
        let idColumn = HideableFeatures.all.map(\.id.count).max() ?? 0
        for feature in HideableFeatures.all where matches(feature, wanted) {
            if feature.category != category {
                category = feature.category
                CLILog.line("\n\(feature.localizedCategory)")
            }
            CLILog.line("  \(feature.id.padded(to: idColumn))  \(feature.localizedName)")
            listed.append([
                "id": .string(feature.id), "name": .string(feature.name),
                "category": .string(feature.category),
                "note": .string(feature.note)
            ])
        }
        CLILog.line(
            listed.isEmpty
                ? t("nothing found for \"%@\"", wanted)
                : "\n\(HideableFeatures.all.count) hideable feature(s). Use with: kmap build … --hide=a,b"
        )
        CLIOutput.result(["features": .array(listed), "total": .int(HideableFeatures.all.count)])
        return listed.isEmpty ? CLIExit.failed : 0
    }

    private func matches(_ feature: HideableFeature, _ wanted: String) -> Bool {
        wanted.isEmpty
            || [feature.name, feature.localizedName, feature.id, feature.category, feature.localizedCategory]
                .contains { $0.lowercased().contains(wanted) }
    }
}
