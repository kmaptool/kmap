import Foundation

struct SplitCommand: CLICommand {
    private static let defaultMapID = 63410001
    /// That of splitter.jar.
    private static let defaultMaxNodes = 1_600_000
    private static let fewestMaxNodes = 1000
    private static let defaultDescription = "map"
    private static let valued: Set<String> = ["output-dir", "mapid", "max-nodes", "description", "use-areas"]

    let arguments: [String]

    func run() -> Int32 {
        let flags = CLIFlags(arguments, valued: Self.valued)
        if let refused = flags.refusal("split") { return refused }
        guard !flags.positionals.isEmpty, let outputDir = flags.value("output-dir") else {
            return CLIOutput.refuse(
                "usage: kmap split <extract.osm.pbf>… --output-dir <dir> [--mapid N]"
                    + " [--max-nodes N] [--description S] [--use-areas areas.list]"
            )
        }
        var areas: [TileArea]?
        if let list = flags.value("use-areas") {
            guard FileTools.exists(URL(fileURLWithPath: list)) else {
                return CLIOutput.failure("file not found: \(list)")
            }
            guard let text = try? String(contentsOfFile: list, encoding: .utf8) else {
                return CLIOutput.failure("cannot read \(list)")
            }
            do { areas = try SplitAreas.of(text) } catch {
                return CLIOutput.failure("\(list): \(ErrorWords.of(error))")
            }
            guard areas?.isEmpty == false else { return CLIOutput.failure("no areas in \(list)") }
        }
        let bad = flags.notWholeNumbers(["mapid", "max-nodes"])
        guard bad.isEmpty else { return CLIOutput.refuse("--\(bad[0]) must be a whole number") }
        let mapID = flags.int("mapid") ?? Self.defaultMapID
        let maxNodes = flags.int("max-nodes") ?? Self.defaultMaxNodes
        guard mapID > 0, maxNodes >= Self.fewestMaxNodes else {
            return CLIOutput.refuse("--mapid must be positive and --max-nodes at least \(Self.fewestMaxNodes)")
        }
        let options = SplitOptions(
            inputs: flags.positionals.map { URL(fileURLWithPath: $0) },
            outputDirectory: URL(fileURLWithPath: outputDir, isDirectory: true),
            mapID: mapID,
            maxNodes: maxNodes,
            description: flags.value("description") ?? Self.defaultDescription,
            areas: areas
        )
        do { try options.validate() } catch { return CLIOutput.refuse(ErrorWords.of(error)) }
        Folders.ensure(options.outputDirectory)
        return Interrupts.stopping { shouldStop in
            do {
                let started = Date()
                let tiles = try TileSplitter(options: options, shouldStop: shouldStop) { CLILog.line($0) }.run()
                SplitAnswer(tiles: tiles, outputDir: outputDir, seconds: Date().timeIntervalSince(started)).give()
                return 0
            } catch is CancellationError {
                return CLIOutput.cancelled()
            } catch {
                return CLIOutput.failure(ErrorWords.of(error))
            }
        }
    }
}
