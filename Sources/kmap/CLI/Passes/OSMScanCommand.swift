import Foundation

/// `kmap osm-scan`: what an extract holds. `--load` rehearses the road repair on it instead.
struct OSMScanCommand: CLICommand {
    let arguments: [String]

    func run() -> Int32 {
        let flags = CLIFlags(arguments, valued: ["dump"], switches: ["load"])
        if let refused = flags.refusal("osm-scan", positionals: 1) { return refused }
        guard let path = flags.positionals.first else {
            return CLIOutput.refuse("usage: kmap osm-scan <file.osm.pbf> [--load [--dump <trace.txt>]]")
        }
        if flags.has("dump"), !flags.has("load") { return CLIOutput.refuse("--dump is used only with --load") }
        if flags.has("load") {
            let dump = flags.value("dump").map { URL(fileURLWithPath: $0) }
            let extract = URL(fileURLWithPath: path)
            if let refusal = OverwriteCheck.refusal("osm-scan", writing: [dump], reading: [extract]) {
                return CLIOutput.refuse(refusal)
            }
            return RoadRepairProbe(extract: extract, dump: dump).run()
        }

        let started = Date()
        var census = OSMCensus()
        do {
            try PBFReader(url: URL(fileURLWithPath: path)).read(into: &census)
        } catch {
            return CLIOutput.failure("cannot read \(path): \(ErrorWords.of(error))")
        }
        let seconds = Date().timeIntervalSince(started)
        CLILog.line("nodes:         \(census.nodes)")
        CLILog.line("ways:          \(census.ways)")
        CLILog.line("routable ways: \(census.roads), points \(census.roadPoints)")
        CLILog.line("obstacles:     \(census.obstacles), points \(census.obstaclePoints)")
        CLILog.line("addresses:     \(census.addresses) object(s) with addr:housenumber")
        CLILog.line(String(format: "read in %.1f s", seconds))
        CLIOutput.result([
            "nodes": .int(census.nodes), "ways": .int(census.ways),
            "addresses": .int(census.addresses),
            "routableWays": .int(census.roads),
            "routablePoints": .int(census.roadPoints),
            "obstacles": .int(census.obstacles),
            "obstaclePoints": .int(census.obstaclePoints),
            "seconds": .double(seconds)
        ])
        return 0
    }
}
