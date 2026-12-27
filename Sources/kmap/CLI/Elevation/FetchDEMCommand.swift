import Foundation

struct FetchDEMCommand: CLICommand {
    private static let defaultSource = ViewfinderDEM.threeArcSeconds

    let arguments: [String]

    func run() async -> Int32 {
        await Interrupts.cancelling { await fetch() }
    }

    private func fetch() async -> Int32 {
        let flags = CLIFlags(arguments, valued: ["source"])
        if let refused = flags.refusal("fetch-dem", positionals: 1) { return refused }
        guard let name = flags.positionals.first else {
            return CLIOutput.refuse("usage: kmap fetch-dem <cell> [--source view1|view3]")
        }
        guard let cell = DegreeCell(name: name) else { return CLIOutput.refuse("bad cell name: \(name)") }
        let id = flags.value("source") ?? Self.defaultSource.sourceID
        guard let source = DEMSources.named(id) as? ViewfinderDEM else {
            return CLIOutput.refuse("--source=\(id) is not one of view1, view3")
        }

        guard let inUse = await CacheClearing.holdingOff(elevation: true) else { return CLIOutput.cancelled() }
        defer { withExtendedLifetime(inUse) {} }
        do {
            let file = source.cachedTile(cell)
            let archives = source.has(cell) ? nil : try await fetched(cell, from: source)
            CLILog.line("\(file.path)  \(FileTools.size(of: file)) bytes")
            CLIOutput.result([
                "area": .string(name), "source": .string(source.sourceID),
                "file": .string(file.path),
                "bytes": .int(Int(FileTools.size(of: file))),
                "archives": archives.map { .int($0) } ?? .null
            ])
            return 0
        } catch  where Task.isCancelled {
            return CLIOutput.cancelled()
        } catch {
            return CLIOutput.failure(ErrorWords.of(error))
        }
    }

    /// Returns how many archives the source has.
    private func fetched(_ cell: DegreeCell, from source: ViewfinderDEM) async throws -> Int {
        let log = Log(showing: CLIOutput.showing)
        defer { LogPrinter.printIfVerbose(log) }
        let server = ServerRecord()
        let index = try await ViewfinderIndex.open(for: source, server: server) { CLILog.line($0) }
        let listed = index.archives(of: cell).count
        CLILog.line("index: \(index.entries.count) archive(s), \(listed) listed for \(cell.name)")
        var download = ViewfinderDownload(
            source: source,
            index: index,
            logger: log,
            server: server,
            runner: ProcessRunner()
        ) { CLILog.line($0) }
        try await download.fetch(cell) {}
        return download.index.entries.count
    }
}
