import Foundation

/// Installs the tools 1 after another.
@MainActor
final class SetupInstalls {
    typealias Recheck = @Sendable (Toolchain) -> [ToolStatus]

    private static let logLines = 400

    let log = Log(limit: SetupInstalls.logLines)
    private(set) var progress = InstallProgress()
    private(set) var stage: SetupStage = .asking

    private let installer: InstallAction?
    private let recheck: Recheck
    private var runner = ProcessRunner()
    private var task: Task<Void, Never>?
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
        let previous = task
        let (id, runner, log, progress, recheck, toolchain) = (run, runner, log, progress, recheck, ctx.toolchain)
        // As the question promises: no package manager, no root.
        let install =
            installer ?? { id, log, runner, progress in
                try await ToolInstall(toolchain: toolchain, log: log, runner: runner, progress: progress)
                    .run(id, downloading: id == .java)
            }
        task = Task { [weak self] in
            // A stopped install keeps its lock until it ends, and may have installed some of the
            // tools.
            await previous?.value
            let wanted = await Task.detached { recheck(toolchain) }.value
            var failure: String?
            for (index, tool) in wanted.enumerated() {
                if Task.isCancelled { return }
                progress.begin(tool.name, index: index + 1, of: wanted.count)
                log.step(t("installing %@", tool.name))
                do {
                    try await install(tool.id, log, runner, progress)
                    log.ok(t("%@ installed", tool.name))
                } catch {
                    if Task.isCancelled { return }
                    failure = ErrorWords.of(error)
                    log.error(failure ?? "")
                    break
                }
            }
            progress.finish()
            guard let self, self.run == id else { return }
            ctx.refreshTools(force: true)
            if let failure {
                self.stage = .failed(failure)
                return
            }
            let canBuild = await Task.detached { toolchain.canBuild }.value
            guard self.run == id else { return }
            self.stage = canBuild ? .ready : .failed(t("something is still missing"))
        }
    }

    func stop() {
        run += 1
        task?.cancel()
        runner.cancel()
        log.warn(t("stopped"))
        stage = .failed(t("stopped"))
    }
}
