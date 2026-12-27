import Foundation

struct DEMCostCommand: CLICommand {
    let arguments: [String]

    func run() async -> Int32 {
        let flags = CLIFlags(arguments, valued: ["sources"])
        if let refused = flags.refusal("dem-cost", positionals: 1) { return refused }
        guard let ids = flags.positionals.first, ids.contains(where: { $0 != "+" }) else {
            return CLIOutput.refuse("usage: kmap dem-cost <region>[+<region>…] [--sources=<list>]")
        }
        let sources = flags.value("sources") ?? BuildRecipe.recommendedDEMSources
        if let refusal = DEMSourceFlag.refusal(of: sources) { return CLIOutput.refuse(refusal) }

        let index = RegionIndex()
        do {
            try await index.load()
        } catch {
            if Task.isCancelled { return CLIOutput.cancelled() }
            return CLIOutput.failure(ErrorWords.of(error))
        }
        let chosen: [Region]
        do { chosen = try BuildRegions.named(ids, in: index) } catch {
            return CLIOutput.refuse(ErrorWords.of(error))
        }

        let started = Date()
        let cells = await ElevationFootprint.cells(of: chosen)
        let estimates = await ElevationCost().estimate(DEMSourceList(sources), cells: cells)
        return DEMCostAnswer(
            regions: chosen,
            sources: sources,
            cells: cells.count,
            estimates: estimates,
            seconds: Date().timeIntervalSince(started)
        ).give()
    }
}
