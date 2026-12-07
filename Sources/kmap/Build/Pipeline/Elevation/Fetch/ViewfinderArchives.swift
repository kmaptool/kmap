import Foundation

struct ViewfinderArchives {
    let log: Log
    let resolutions: [Int]
    private(set) var indexes: [Int: ViewfinderDEM.Index] = [:]
    private let downloader: Downloader
    private let runner: ProcessRunner

    init(context: BuildContext, resolutions: [Int]) async throws {
        log = context.log
        self.resolutions = resolutions
        downloader = Downloader(log: context.log)
        runner = context.control.makeRunner()
        for resolution in resolutions {
            indexes[resolution] = try await ViewfinderDEM.index(resolution) { context.log.append($0) }
        }
    }

    /// At the first resolution that has the cell.
    /// - Parameter begins: called before each download.
    /// - Returns: `trouble` where an archive that should hold the cell did not come. Without it, a
    /// cell not found is sea.
    mutating func fetch(_ cell: String, begins: () -> Void) async throws -> (found: Bool, tried: Bool, trouble: Error?)
    {
        var tried = false
        var trouble: Error?
        for resolution in resolutions {
            let cached = ViewfinderDEM.cachedTile(cell, resolution: resolution)
            if ViewfinderDEM.isComplete(cached, resolution: resolution) { return (true, tried, nil) }
            guard var index = indexes[resolution] else { continue }
            // On a throw too: a fetch finding a claimed cell missing corrects the index.
            defer { indexes[resolution] = index }
            do {
                try Task.checkCancellation()
                begins()
                tried = true
                _ = try await ViewfinderDEM.fetch(
                    cell,
                    resolution: resolution,
                    index: &index,
                    downloader: downloader,
                    runner: runner
                ) { [log] in log.append($0) }
                return (true, tried, nil)
            } catch {
                // Or a stop on the last cell reads as open sea.
                if error is CancellationError || Task.isCancelled { throw CancellationError() }
                if case ViewfinderTrouble.unreachable = error { trouble = error }
            }
        }
        return (false, tried, trouble)
    }
}
