import Foundation

/// `lock` guards all that is shared.
final class ProcessRunner: @unchecked Sendable {
    private static let cancelGrace: TimeInterval = 3

    private let lock = NSLock()
    private var current: Process?
    private var currentLatch: ExitLatch?
    private var terminated = false

    /// Ends the wait whether or not the signal was answered: a forked child may hold the pipe
    /// open.
    func cancel() {
        guard let (process, latch) = markCancelled() else { return }
        ChildProcess.ask(process)
        // `cancelGrace` to exit, then SIGKILL. Tracked until then, so a kmap leaving sooner stops
        // it.
        DispatchQueue.global().asyncAfter(deadline: .now() + Self.cancelGrace) {
            ChildProcess.insist(on: process)
            ChildProcess.untrack(process)
        }
        latch.signal()
    }

    /// Throws on a non-zero exit unless `allowFailure`.
    /// - Parameter alone: a stop signals the command, not its group.
    @discardableResult
    func run(
        _ executable: String,
        _ arguments: [String],
        cwd: URL? = nil,
        environment: [String: String]? = nil,
        allowFailure: Bool = false,
        alone: Bool = false,
        onLine: @escaping (String) -> Void
    ) async throws -> Result {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: executable)
        process.arguments = arguments
        if let cwd { process.currentDirectoryURL = cwd }
        if let environment {
            var env = ProcessInfo.processInfo.environment
            for (k, v) in environment { env[k] = v }
            process.environment = env
        }

        let pipe = Pipe()
        process.standardOutput = pipe
        process.standardError = pipe
        // Or the child inherits the terminal in raw mode and waits for an answer.
        process.standardInput = ChildProcess.emptyInput

        // It may exit at once.
        let latch = ExitLatch()
        process.terminationHandler = { _ in latch.signal() }

        guard !ChildProcess.isLeaving, beginRun(process, latch) else { throw ProcessRunError.cancelled }

        let collector = LineCollector(onLine: onLine)
        let handle = pipe.fileHandleForReading
        // True once no more is read. Removing the handler does not wait for a call under way.
        let closed = Locked(false)
        handle.readabilityHandler = { fh in
            closed.withLock { closed in
                guard !closed else { return }
                let data = fh.availableData
                if !data.isEmpty { collector.ingest(bytes: data) }
            }
        }

        do {
            try process.run()
            ChildProcess.track(process, alone: alone)
        } catch {
            handle.readabilityHandler = nil
            // Or a failed launch leaks a descriptor.
            try? handle.close()
            _ = endRun()
            throw ProcessRunError.launchFailed(error.localizedDescription)
        }

        await withTaskCancellationHandler {
            await withCheckedContinuation { (continuation: CheckedContinuation<Void, Never>) in
                latch.wait(continuation)
            }
        } onCancel: {
            self.cancel()
        }
        // `readToEnd()` waits for the pipe to close, which a forked grandchild may hold open.
        handle.readabilityHandler = nil
        let wasCancelled = endRun()
        // `cancel()` does so once it is surely gone.
        if !wasCancelled { ChildProcess.untrack(process) }
        closed.withLock { closed in
            closed = true
            // The pipe may be held open by something that outlived the signal.
            guard !wasCancelled else { return }
            drainWithoutWaiting(handle, into: collector)
            collector.finish()
        }
        try? handle.close()

        // The exit status of a live process traps.
        if wasCancelled { throw ProcessRunError.cancelled }
        // Stopped by kmap's own leaving.
        if ChildProcess.isLeaving, process.terminationStatus != 0 { throw ProcessRunError.cancelled }

        let finalTail = collector.snapshot
        let code = process.terminationStatus
        if code != 0 && !allowFailure {
            throw ProcessRunError.failed(
                command: (executable as NSString).lastPathComponent,
                exitCode: code,
                tail: finalTail
            )
        }
        return Result(exitCode: code, tail: finalTail)
    }

    // Async callers may not take the lock.
    private func markCancelled() -> (Process, ExitLatch)? {
        lock.lock()
        terminated = true
        let process = current
        let latch = currentLatch
        lock.unlock()
        guard let process, let latch else { return nil }
        return (process, latch)
    }

    private func beginRun(_ process: Process, _ latch: ExitLatch) -> Bool {
        lock.lock()
        defer { lock.unlock() }
        if terminated { return false }
        current = process
        currentLatch = latch
        return true
    }

    private func endRun() -> Bool {
        lock.lock()
        defer { lock.unlock() }
        current = nil
        currentLatch = nil
        return terminated
    }

    private func drainWithoutWaiting(_ handle: FileHandle, into collector: LineCollector) {
        ChildProcess.readWhatIsWaiting(handle) { collector.ingest(bytes: $0) }
    }
}
