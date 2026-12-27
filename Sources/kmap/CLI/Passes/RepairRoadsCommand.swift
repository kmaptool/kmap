import Foundation

/// `kmap repair-roads`: the annotation pass of a build on its own.
struct RepairRoadsCommand: CLICommand {
    /// For the names of the repaired links.
    private static let languages = ["ru", "en"]

    let arguments: [String]

    static func pass(_ flags: CLIFlags, from source: URL, to destination: URL) -> AnnotatePass {
        var pass = AnnotatePass(source: source, destination: destination)
        let elevation =
            flags.value("sources").map {
                DEMDirectories.ranked(chosen: DEMSourceList($0).ids)
            } ?? [CopernicusDEM.glo30.cacheDirectory]
        pass.repair = RepairScanOptions(
            radius: flags.double("limit") ?? BuildRecipe.defaultHealRadius,
            bridgesObstacles: !flags.has("no-bridges"),
            terrain: .folders(elevation)
        )
        pass.language = flags.value("labels") ?? pass.language
        pass.labels.dropsRepeatedDescriptions = flags.has("drop-duplicate-descriptions")
        pass.markDuplicateVenues = flags.has("mark-duplicate-venues")
        return pass
    }

    func run() -> Int32 {
        let flags = CLIFlags(
            arguments,
            valued: ["labels", "limit", "sources"],
            switches: ["no-bridges", "drop-duplicate-descriptions", "mark-duplicate-venues"]
        )
        if let refused = flags.refusal("repair-roads", positionals: 2) {
            return refused
        }
        let files = flags.positionals
        guard files.count >= 2 else {
            return CLIOutput.refuse(
                "usage: kmap repair-roads <in.osm.pbf> <out.osm.pbf> [--labels ru|en]"
                    + " [--limit M] [--drop-duplicate-descriptions] [--mark-duplicate-venues]"
                    + " [--no-bridges] [--sources=<list>]"
            )
        }
        let source = URL(fileURLWithPath: files[0]), destination = URL(fileURLWithPath: files[1])
        if let refusal = OverwriteCheck.refusal("repair-roads", writing: [destination], reading: [source]) {
            return CLIOutput.refuse(refusal)
        }
        if let refusal = flags.value("sources").flatMap(DEMSourceFlag.refusal) { return CLIOutput.refuse(refusal) }
        if let language = flags.value("labels"), !Self.languages.contains(language) {
            return CLIOutput.refuse("--labels=\(language) is not one of " + Self.languages.joined(separator: ", "))
        }
        // The search grid grows with the square of the reach.
        let radii = BuildOptions.repairRadiusMetres
        let pass = Self.pass(flags, from: source, to: destination)
        guard flags.notNumbers(["limit"]).isEmpty, radii.contains(pass.repair.radius) else {
            return CLIOutput.refuse(
                "--limit must be metres, \(Int(radii.lowerBound)) to \(Int(radii.upperBound))"
            )
        }
        return Interrupts.stopping { shouldStop in
            var pass = pass
            pass.shouldStop = shouldStop
            let started = Date()
            do {
                let tally = try pass.run { note in CLILog.line(note) }
                RepairRoadsAnswer(out: files[1], tally: tally, seconds: Date().timeIntervalSince(started)).give()
                return 0
            } catch is CancellationError {
                return CLIOutput.cancelled()
            } catch {
                return CLIOutput.failure("repair-roads failed: \(ErrorWords.of(error))")
            }
        }
    }
}
