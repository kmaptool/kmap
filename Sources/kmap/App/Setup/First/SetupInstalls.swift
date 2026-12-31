import Foundation

/// Installs the missing tools in turn.
@MainActor
final class SetupInstalls {
    /// - Returns: the missing tools.
    typealias Recheck = @Sendable (Toolchain) -> [ToolStatus]

    private static let logLines = 400

    let log = Log(limit: SetupInstalls.logLines)
    private(set) var progress = InstallProgress()
    private(set) var stage: SetupStage = .asking

    private let installer: InstallAction?
    private let recheck: Recheck
    private var runner = ProcessRunner()
    private var task: Task<Void, Never>?
    /// The number of the run. A stopped one no longer changes the screen.
    private var run = 0

    init(installer: InstallAction?, recheck: @escaping Recheck) {
        self.installer = installer
        self.recheck = recheck
    }

    func start(_ ctx: AppContext) {
        stage = .installing
        run += 1
        runner = ProcessRunner()
        progress = InstallProgress()
        let previous = task, id = run, toolchain = ctx.toolchain
        let (runner, log, progress, recheck) = (runner, log, progress, recheck)
        let install = installer ?? Self.install(in: toolchain)
        task = Task { [weak self] in
            // A stopped run holds the lock of its install until it ends, and may have installed
            // some of the tools.
            await previous?.value
            let missing = await Task.detached { recheck(toolchain) }.value
            var failure: String?, installed: [ToolID] = []
            do {
                try await Self.install(
                    missing,
                    by: install,
                    into: &installed,
                    log: log,
                    runner: runner,
                    progress: progress
                )
            } catch {
                failure = ErrorWords.of(error)
                // A stop is logged already.
                if !Task.isCancelled { log.error(failure ?? "") }
            }
            progress.finish()
            // A stopped run may have installed some of the tools.
            ctx.tools.refresh(after: installed)
            guard let self, self.run == id else { return }
            if failure == nil, !(await Task.detached { toolchain.canBuild }.value) {
                failure = t("something is still missing")
            }
            guard self.run == id else { return }
            self.stage = failure.map(SetupStage.failed) ?? .ready
        }
    }

    func stop() {
        run += 1
        task?.cancel()
        runner.cancel()
        log.warn(t("stopped"))
        stage = .failed(t("stopped"))
    }

    /// Without a package manager and root.
    private static func install(in toolchain: Toolchain) -> InstallAction {
        { id, log, runner, progress in
            try await ToolInstall(toolchain: toolchain, log: log, runner: runner, progress: progress)
                .run(id, downloading: id == .java)
        }
    }

    private static func install(
        _ tools: [ToolStatus],
        by install: InstallAction,
        into installed: inout [ToolID],
        log: Log,
        runner: ProcessRunner,
        progress: InstallProgress
    ) async throws {
        for (index, tool) in tools.enumerated() {
            try Task.checkCancellation()
            progress.begin(tool.name, index: index + 1, of: tools.count)
            log.step(t("installing %@", tool.name))
            try await install(tool.id, log, runner, progress)
            installed.append(tool.id)
            log.ok(t("%@ installed", tool.name))
        }
    }
}
