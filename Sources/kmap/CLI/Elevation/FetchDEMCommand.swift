import Foundation

struct FetchDEMCommand: CLICommand {
    private static let defaultSource = "view3"

    let arguments: [String]

    func run() async -> Int32 {
        await Interrupts.cancelling { await fetch() }
    }

    private func fetch() async -> Int32 {
        let flags = CLIFlags(arguments, valued: ["source"])
        if let refused = flags.refusal("fetch-dem", positionals: 1) { return refused }
        guard let area = flags.positionals.first else {
            return CLIOutput.refuse("usage: kmap fetch-dem <area> [--source view1|view3]")
        }
        let source = flags.value("source") ?? Self.defaultSource
        guard let resolution = ["view1": 1, "view3": 3][source] else {
            return CLIOutput.refuse("--source=\(source) is not one of view1, view3")
        }

        // Keeps the cache from being cleared.
        Paths.ensure(Paths.locks)
        guard let inUse = await HeldLock.waiting(for: CacheClearing.inUseLock(elevation: true), shared: true) else {
            return CLIOutput.cancelled()
        }
        defer { withExtendedLifetime(inUse) {} }
        do {
            let (file, archives) = try await fetched(area, resolution: resolution)
            CLILog.line("\(file.path)  \(FileTools.size(of: file)) bytes")
            CLIOutput.result([
                "area": .string(area), "source": .string(source),
                "file": .string(file.path),
                "bytes": .int(Int(FileTools.size(of: file))),
                "archives": .int(archives)
            ])
            return 0
        } catch  where Task.isCancelled {
            return CLIOutput.cancelled()
        } catch {
            return CLIOutput.failure(ErrorWords.of(error))
        }
    }

    private func fetched(_ area: String, resolution: Int) async throws -> (file: URL, archives: Int) {
        let log = Log(showing: CLIOutput.showing)
        defer { LogPrinter.printIfVerbose(log) }
        var index = try await ViewfinderDEM.index(resolution) { CLILog.line($0) }
        CLILog.line("index: \(index.entries.count) archive(s), \(index.urls(for: area).count) listed for \(area)")
        let file = try await ViewfinderDEM.fetch(
            area,
            resolution: resolution,
            index: &index,
            downloader: Downloader(log: log),
            runner: ProcessRunner()
        ) { CLILog.line($0) }
        return (file, index.entries.count)
    }
}
