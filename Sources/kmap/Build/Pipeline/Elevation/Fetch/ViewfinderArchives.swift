import Foundation

/// The archives of Viewfinder, looked through source by source.
struct ViewfinderArchives {
    private let sources: [ViewfinderDEM]
    private var downloads: [ViewfinderDEM: ViewfinderDownload] = [:]
    /// Why a source has no index. Its cells are not known then.
    private var troubles: [ViewfinderDEM: ViewfinderTrouble] = [:]

    init(context: BuildContext, sources: [ViewfinderDEM], flight: Flight) async throws {
        let log = context.log, server = context.control.servers, runner = context.control.makeRunner()
        self.sources = sources
        for source in sources {
            do {
                downloads[source] = ViewfinderDownload(
                    source: source,
                    index: try await ViewfinderIndex.open(for: source, server: server) { log.append($0) },
                    logger: log,
                    flight: flight,
                    server: server,
                    runner: runner
                ) { log.append($0) }
            } catch let trouble as ViewfinderTrouble {
                log.warn(ErrorWords.of(trouble))
                troubles[source] = trouble
            }
        }
    }

    /// From the first source that has the cell.
    /// - Parameter begins: called before each download.
    /// - Returns: `trouble` where the cell may be in an archive that did not come. Without it, a
    ///   cell not found is sea.
    mutating func fetch(
        _ cell: DegreeCell,
        begins: () -> Void
    ) async throws -> (found: Bool, trouble: ViewfinderTrouble?) {
        var trouble: ViewfinderTrouble?
        for source in sources {
            if source.has(cell) { return (true, nil) }
            trouble = Self.graver(trouble, troubles[source])
            do {
                try Task.checkCancellation()
                try await downloads[source]?.fetch(cell, begins: begins)
                if source.has(cell) { return (true, nil) }
            } catch let failure as ViewfinderTrouble {
                // Or a stop on the last cell reads as open sea.
                try Task.checkCancellation()
                if !failure.isSea { trouble = Self.graver(trouble, failure) }
            }
        }
        return (false, trouble)
    }

    /// One of a source goes before one of an archive.
    private static func graver(_ one: ViewfinderTrouble?, _ other: ViewfinderTrouble?) -> ViewfinderTrouble? {
        guard let one, let other else { return one ?? other }
        return !one.isOfTheSource && other.isOfTheSource ? other : one
    }
}
