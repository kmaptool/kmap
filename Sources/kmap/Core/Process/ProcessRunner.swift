import Foundation

/// Once cancelled it runs nothing more.
final class ProcessRunner: Sendable {
    private typealias Current = (process: Process, alone: Bool, latch: ExitLatch, exited: ExitLatch)

    private static let cancelGrace: TimeInterval = 3

    private let tools: RunningTools
    private let state = Locked<(current: Current?, isCancelled: Bool)>((nil, false))

    init(tools: RunningTools = .shared) { self.tools = tools }

    /// The run returns once the tool exits, or after `cancelGrace` and a kill.
    func cancel() {
        let current = state.withLock { state -> Current? in
            // Once: later the tool may be untracked, and its group be signalled with it.
            guard !state.isCancelled else { return nil }
            state.isCancelled = true
            return state.current
        }
        guard let (process, alone, latch, exited) = current else { return }
        // Not by `tools`: the tool may not be tracked yet.
        ProcessSignal.ask(process, alone: alone)
        // Tracked until then: the program may end sooner.
        DispatchQueue.global().asyncAfter(deadline: .now() + Self.cancelGrace) { [tools] in
            ProcessSignal.insist(on: process, alone: alone)
            tools.untrack(process)
            exited.signal()
        }
        latch.signal()
    }

    /// - Parameter alone: a stop signals the tool, not its group.
    @discardableResult
    func run(
        _ executable: String,
        _ arguments: [String],
        cwd: URL? = nil,
        environment: [String: String] = [:],
        allowFailure: Bool = false,
        alone: Bool = false,
        onLine: @escaping (String) -> Void
    ) async throws -> ProcessResult {
        let process = Self.process(executable, arguments, cwd, environment)
        let latch = ExitLatch()
        let exited = ExitLatch()
        process.terminationHandler = { _ in
            latch.signal()
            exited.signal()
        }
        guard !tools.isLeaving, begin((process, alone, latch, exited)) else { throw ProcessRunError.cancelled }

        let lines = LineCollector(onLine: onLine)
        // Read on after a cancel, or the tool dies of SIGPIPE before it cleans up.
        let output = PipeReader { [state] bytes in
            if !state.withLock({ $0.isCancelled }) { lines.ingest(bytes: bytes) }
        }
        process.standardOutput = output.pipe
        process.standardError = output.pipe
        output.start()
        do {
            try process.run()
            tools.track(process, alone: alone)
            // Cancelled before it ran, it was not stopped.
            if state.withLock({ $0.isCancelled }) { tools.ask(process) }
        } catch {
            output.finish(reading: false)
            _ = end()
            throw ProcessRunError.launchFailed(error.localizedDescription)
        }
        await withTaskCancellationHandler {
            await withCheckedContinuation { latch.wait($0) }
        } onCancel: {
            self.cancel()
        }

        let wasCancelled = end()
        // A tool still writing would refill what the caller removes.
        if wasCancelled { await withCheckedContinuation { exited.wait($0) } }
        // `cancel()` untracks it later.
        if !wasCancelled { tools.untrack(process) }
        output.finish(reading: !wasCancelled)
        // The exit status of a live process traps.
        if wasCancelled { throw ProcessRunError.cancelled }
        lines.finish()
        let result = ProcessResult(exitCode: process.terminationStatus, tail: lines.snapshot)
        guard result.exitCode != 0 else { return result }
        if tools.isLeaving { throw ProcessRunError.cancelled }
        if allowFailure { return result }
        throw ProcessRunError.failed(
            command: (executable as NSString).lastPathComponent,
            exitCode: result.exitCode,
            tail: result.tail
        )
    }

    private static func process(
        _ executable: String,
        _ arguments: [String],
        _ cwd: URL?,
        _ environment: [String: String]
    ) -> Process {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: executable)
        process.arguments = arguments
        process.standardInput = ChildStreams.empty
        if let cwd { process.currentDirectoryURL = cwd }
        if !environment.isEmpty {
            process.environment = ProcessInfo.processInfo.environment.merging(environment) { $1 }
        }
        return process
    }

    private func begin(_ run: Current) -> Bool {
        state.withLock { state in
            guard !state.isCancelled else { return false }
            state.current = run
            return true
        }
    }

    /// Returns whether the run was cancelled.
    private func end() -> Bool {
        state.withLock { state in
            state.current = nil
            return state.isCancelled
        }
    }
}
