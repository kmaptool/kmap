import Foundation

final class BuildControl: Sendable {
    /// Of the downloads of the whole build.
    let servers = ServerRecord()

    private let state = Locked(BuildControlState())

    var wasCancelled: Bool { state.withLock { $0.cancelled } }

    /// Also while kmap is leaving.
    var isCancelled: Bool { wasCancelled || RunningTools.shared.isLeaving }

    /// For work on its own threads, which task cancellation misses.
    var stopAsked: @Sendable () -> Bool {
        { [state] in state.withLock { $0.cancelled || $0.settling } }
    }

    func cancel() {
        let stops = state.withLock { state in
            state.cancelled = true
            return state.stops
        }
        for stop in stops { stop() }
    }

    /// For a stop that came from within: everything it would stop has ended.
    func markCancelled() { state.withLock { $0.cancelled = true } }

    /// A stop at the last step, with the maps in place, does not count.
    func forgetCancel() { state.withLock { $0.cancelled = false } }

    func settling<T>(_ body: () async -> T) async -> T {
        state.withLock { $0.settling = true }
        defer { state.withLock { $0.settling = false } }
        return await body()
    }

    /// A stage may end early on its own; the next must not start.
    func stopIfCancelled() throws {
        if isCancelled || Task.isCancelled { throw CancellationError() }
    }

    func rethrowIfCancelled(_ error: Error) throws {
        if error.isStop || (error as? URLError)?.code == .cancelled || isCancelled || Task.isCancelled {
            throw CancellationError()
        }
    }

    /// Rethrows what ends the build whatever could be left out of the map: a stop, or a full disk.
    func rethrowIfFinal(_ error: Error) throws {
        try rethrowIfCancelled(error)
        if FileTools.isOutOfSpace(error) { throw error }
    }

    /// At once if the stop came first: the 2 can race.
    func onCancel(_ stop: @escaping @Sendable () -> Void) {
        let cancelled = state.withLock { state -> Bool in
            state.stops.append(stop)
            return state.cancelled
        }
        if cancelled { stop() }
    }

    func makeRunner() -> ProcessRunner {
        let runner = ProcessRunner()
        onCancel { runner.cancel() }
        return runner
    }

    func makeDownloader(_ log: Log) -> Downloader {
        let downloader = Downloader(log: log, server: servers)
        onCancel { downloader.cancel() }
        return downloader
    }
}
