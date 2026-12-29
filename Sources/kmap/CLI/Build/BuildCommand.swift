import Foundation

/// `kmap build`. Every choice of the build form has a flag.
struct BuildCommand: CLICommand {
    let arguments: [String]

    static func apply(_ flags: CLIFlags, to settings: inout Settings) {
        if flags.has("keep-work") { settings.keepWorkFiles = true }
        if let out = flags.value("out") { settings.outputDirectory = out }
        if let work = flags.value("work") { settings.workDirectory = work }
    }
    var readsSettings: Bool { true }

    func run() async -> Int32 {
        let flags = CLIFlags(arguments, valued: BuildOptionNames.valued)
        if let refusal = BuildArguments.refusal(of: flags, in: arguments) { return CLIOutput.refuse(refusal) }

        let store = SettingsStore()
        store.overrideForRun { Self.apply(flags, to: &$0) }
        var asked = BuildOptions(flags)
        let profile = flags.value("profile")
        guard let choices = StartingChoices.of(profile: profile, in: store) else {
            if let profile, !profile.isEmpty { asked.refused.append(ProfileNames.notFound(profile)) }
            return CLIOutput.refuse(asked.refused)
        }
        for name in BuildOptionNames.unknown(in: flags) {
            asked.refused.append(BuildArguments.unknownOption(name))
        }
        guard let request = BuildRequest(&asked, choices: choices, store: store, catalog: StyleCatalog()) else {
            return CLIOutput.refuse(asked.refused)
        }

        if let memory = request.memoryGB { MachineMemory.set(gigabytes: memory) }
        // After the flags: the index may have to be downloaded.
        let index = RegionIndex()
        do {
            try await index.load()
        } catch {
            if Task.isCancelled { return CLIOutput.cancelled() }
            return CLIOutput.failure(ErrorWords.of(error))
        }
        let regions: [Region]
        do { regions = try BuildRegions.buildable(flags.positionals[0], in: index) } catch {
            return CLIOutput.refuse(ErrorWords.of(error))
        }
        return await build(request.recipe(for: regions, in: index), store: store)
    }

    private func build(_ recipe: BuildRecipe, store: SettingsStore) async -> Int32 {
        let toolchain = Toolchain(settings: store)
        guard toolchain.canBuild else {
            let missing = ToolStatus.missing(in: toolchain.status()).map(\.id.rawValue)
            return CLIOutput.refuse("\(missing.joined(separator: " and ")) missing — run: kmap install")
        }
        let pipeline = BuildPipeline(
            recipe: recipe,
            settings: store,
            toolchain: toolchain,
            showing: CLIOutput.showing
        )
        // Watched before the pipeline starts a tool.
        let watch = InterruptWatch { pipeline.cancel() }
        defer { watch.stop() }
        pipeline.start()
        return await BuildFollower(pipeline: pipeline).follow()
    }
}
