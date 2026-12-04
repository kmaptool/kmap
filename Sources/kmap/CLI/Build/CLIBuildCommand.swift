import Foundation

/// `kmap build`. Every choice of the form has a flag.
extension CLI {
    static let mapNameHint = "a map name with spaces goes in quotes, as --map-name=\"Lorem Ipsum Map\""

    static func regionRefusal(_ flags: Flags, arguments: [String]) -> String? {
        guard flags.positionals.count != 1 else { return nil }
        guard let second = flags.positionals.dropFirst().first else {
            return "build needs a region id, e.g. austria"
        }
        // Its value would read as a region.
        let unknown = unknownBuildOptions(in: flags)
        guard unknown.isEmpty else {
            return unknown.map { "--\($0) is not an option of `kmap build` — see `kmap help`" }
                .joined(separator: "; ")
        }
        // After an option that takes a value only with `=`.
        for (at, word) in arguments.enumerated().dropFirst() where flags.positionals.contains(word) {
            let before = arguments[at - 1]
            if valuedOnlyAfterEquals.map({ "--" + $0 }).contains(before) {
                return "\"\(word)\" follows \(before), which takes a value only after =,"
                    + " as \(before)=\(word); several regions are joined with +"
            }
        }
        // An unquoted map name leaves its later words alone.
        for (at, word) in arguments.enumerated().dropFirst() where flags.positionals.contains(word) {
            var back = at - 1
            while back > 0, flags.positionals.contains(arguments[back]) { back -= 1 }
            if arguments[back].hasPrefix("--map-name=") || (back > 0 && arguments[back - 1] == "--map-name") {
                return mapNameHint + "; several regions are joined with +"
            }
        }
        return "build takes one region id, and \"\(second)\" is a second;"
            + " several regions are joined with +, e.g. austria+germany"
    }

    static func build(_ arguments: [String]) async -> Int32 {
        let flags = Flags(arguments, valued: buildValuedOptions)
        if let refusal = regionRefusal(flags, arguments: arguments) { return CLIOutput.refuse(refusal) }
        let regionID = flags.positionals[0]

        // For this run only: an `--out=` does not become the stored folder.
        let store = SettingsStore()
        store.overrideForRun { settings in
            if flags.has("keep-work") { settings.keepWorkFiles = true }
            if let out = flags.value("out") { settings.outputDirectory = out }
            if let work = flags.value("work") { settings.workDirectory = work }
        }
        let toolchain = Toolchain(settings: store)
        let catalog = StyleCatalog()

        guard let choices = chosenChoices(flags.value("profile"), in: store) else {
            return CLIOutput.refuse("no profile called \"\(flags.value("profile") ?? "")\" — see `kmap profiles`")
        }

        var asked = BuildOptions(flags)
        for name in unknownBuildOptions(in: flags) {
            asked.refused.append("--\(name) is not an option of `kmap build` — see `kmap help`")
        }
        guard let request = BuildRequest(&asked, choices: choices, store: store, catalog: catalog) else {
            return CLIOutput.refuse(asked.refused)
        }

        // Only after every flag is accepted.
        let index = RegionIndex()
        do {
            try await index.load()
        } catch {
            return CLIOutput.failure("\(error.localizedDescription)")
        }
        let chosen: [Region]
        switch chosenRegions(regionID, in: index) {
        case .success(let found): chosen = found
        case .failure(let refusal): return CLIOutput.refuse(refusal.why)
        }
        let recipe = request.recipe(for: chosen, in: index)

        guard toolchain.canBuild else {
            let missing = Toolchain.missingRequirements(in: toolchain.status()).map(\.id)
            return CLIOutput.refuse("\(missing.joined(separator: " and ")) missing — run: kmap install")
        }

        let pipeline = BuildPipeline(
            recipe: recipe,
            settings: store,
            toolchain: toolchain,
            showing: CLIOutput.showing
        )
        // Watched before the first tool can start.
        let interrupts = watchInterrupts { pipeline.cancel() }
        defer { interrupts.stop() }
        pipeline.start()
        return await follow(pipeline)
    }
}
