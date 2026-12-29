import Foundation

/// Keeps an installed patch current.
final class PatchRenewal: Sendable {
    typealias Build = @Sendable (InstallContext) async throws -> Void

    static let shared = PatchRenewal { try await PatchBuild(context: $0).run() }

    /// 1 rebuild at a time, and none after a failed one.
    private let state = Locked<(current: PatchRebuild?, failure: String?)>((nil, nil))
    private let build: Build

    init(_ build: @escaping Build) { self.build = build }

    /// Of the rebuild that failed in this run of the program.
    var failure: String? { state.withLock { $0.failure } }

    /// After an install that may have removed the cause.
    func forgetFailure() { state.withLock { $0.failure = nil } }

    /// A stopped caller stops waiting. The rebuild is stopped with the last caller, which waits for
    /// its end.
    /// - Returns: whether the patch is current.
    @discardableResult
    func run(_ toolchain: Toolchain, log: Log) async -> Bool {
        func warn(_ failure: String?) {
            if let failure { log.warn("the mkgmap patch was not rebuilt: " + failure) }
        }
        guard let rebuild = joined(toolchain, log) else {
            warn(failure)
            return false
        }
        let answer = PatchRenewalAnswer()
        let outcome: PatchRebuild.Outcome = await withTaskCancellationHandler {
            await withCheckedContinuation { continuation in
                answer.wait(continuation)
                Task.detached {
                    if answer.give(await rebuild.task.value) { _ = rebuild.leave() }
                }
            }
        } onCancel: {
            if answer.give((false, nil)), rebuild.leave() { rebuild.task.cancel() }
        }
        // It ends soon after a stop. Its folder must be removed before the program ends.
        if rebuild.task.isCancelled { _ = await rebuild.task.value }
        warn(outcome.failure)
        return outcome.renewed
    }

    private func joined(_ toolchain: Toolchain, _ log: Log) -> PatchRebuild? {
        state.withLock { state in
            if let current = state.current, current.join() { return current }
            guard state.failure == nil else { return nil }
            let id = UUID()
            let task = Task.detached { [self] in
                defer { self.state.withLock { if $0.current?.id == id { $0.current = nil } } }
                return await rebuild(toolchain, log)
            }
            let made = PatchRebuild(id: id, task: task)
            state.current = made
            return made
        }
    }

    private func rebuild(_ toolchain: Toolchain, _ log: Log) async -> PatchRebuild.Outcome {
        guard toolchain.patchIsStale else { return (toolchain.mkgmapIsPatched, nil) }
        // Before the locks, as the deletion takes a while.
        StagingSweep.run()
        Folders.ensure(Paths.locks)
        // In this order, as an install waits for the tools with the lock of mkgmap held.
        guard let mkgmap = await HeldLock.waiting(for: InstallLock.mkgmap.file),
            let tools = await HeldLock.waiting(for: ToolSwap.inUseLock, shared: true)
        else { return (false, nil) }
        defer { withExtendedLifetime((tools, mkgmap)) {} }
        // Another kmap may have built it.
        toolchain.invalidate()
        guard toolchain.patchIsStale else { return (toolchain.mkgmapIsPatched, nil) }
        do {
            // The runner of a caller is stopped with the caller.
            try await build(
                InstallContext(toolchain: toolchain, log: log, runner: ProcessRunner(), sparingBuilds: false)
            )
            toolchain.invalidate()
            return (true, nil)
        } catch {
            toolchain.invalidate()
            guard !Task.isCancelled, !error.isStop else { return (false, nil) }
            let reason = ErrorWords.of(error)
            state.withLock { $0.failure = reason }
            return (false, reason)
        }
    }
}
