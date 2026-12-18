import Foundation

@MainActor
final class ToolchainInstalls {
    private static let logLines = 500

    let queue = InstallQueue()
    let log = Log(limit: ToolchainInstalls.logLines)
    var message: String?
    var question: ToolQuestion?

    private let installer: InstallAction?

    init(installer: InstallAction?) { self.installer = installer }

    func update(_ tool: ToolStatus, _ ctx: AppContext) {
        guard !refusesBusy(tool, ctx) else { return }
        switch ToolUpdateAction(for: tool, ctx) {
        case .nothing(let reason):
            message = reason
            // Fetched meanwhile by another kmap: the row offers it no more.
            if ctx.packs.news[tool.id] != nil { ctx.packs.forget(tool.id) }
        case .install: install(tool, ctx)
        case .fetch: start(tool, ctx, force: true)
        }
    }

    /// A root install is confirmed every time.
    func install(_ tool: ToolStatus, _ ctx: AppContext) {
        guard !refusesBusy(tool, ctx) else { return }
        if let command = PackageInstall.rootCommand(for: tool.id) {
            question = .installAsRoot(tool.id)
            message = t("this installs a system package as root:  %@   (y/n)", command)
            return
        }
        start(tool, ctx)
    }

    func installAllMissing(_ tools: [ToolStatus], _ ctx: AppContext) {
        let wanted = tools.filter {
            !$0.isFinished && $0.installable && !$0.isOptional && !queue.isInstalling($0.id)
        }
        guard !wanted.isEmpty else {
            message = t("nothing left to install")
            return
        }
        let asRoot = wanted.filter { PackageInstall.rootCommand(for: $0.id) != nil }
        for tool in wanted where !asRoot.contains(where: { $0.id == tool.id }) { start(tool, ctx) }
        if !asRoot.isEmpty {
            message = t("needs root, press Enter on its row: %@", asRoot.map(\.name).joined(separator: ", "))
        }
    }

    /// Only the patch can be removed.
    func remove(_ tool: ToolStatus, _ ctx: AppContext, confirmed: Bool = false) {
        guard !refusesBusy(tool, ctx) else { return }
        // The patch is compiled with Java, for example.
        if let user = queue.blockers(of: tool.id).first {
            message =
                queue.isWaiting(user)
                ? t("%@ is waiting to install", name(of: user, ctx)) : t("%@ is still installing", name(of: user, ctx))
            return
        }
        guard tool.id == .patch, tool.removable else {
            message = t("%@ cannot be removed", tool.name)
            return
        }
        guard !refusesRenewed(tool, ctx) else { return }
        guard confirmed else {
            question = .remove(tool.id)
            message = t("remove %@?  (y/n)", tool.name)
            return
        }
        do {
            try PatchRemoval(toolchain: ctx.toolchain, log: log, isUnused: tool.isUnused).run()
            message = t("%@ removed", tool.name)
            ctx.refreshTools(force: true)
        } catch {
            message = ErrorWords.of(error)
        }
    }

    func start(_ tool: ToolStatus, _ ctx: AppContext, force: Bool = false) {
        guard force || !tool.isFinished else {
            message = t("%@ is already installed", tool.name)
            return
        }
        guard tool.installable else {
            message = tool.note ?? t("%@ has to be installed by hand", tool.name)
            return
        }
        guard !refusesRenewed(tool, ctx) else { return }
        message = nil
        if queue.admit(tool.id) {
            launch(tool, ctx)
        } else {
            message = waitingNote(for: tool.id, ctx)
        }
    }

    func stopAll() {
        queue.stopAll()
        log.warn(t("stopped"))
        message = nil
    }

    func waitingNote(for id: ToolID, _ ctx: AppContext) -> String {
        t("waiting for %@", queue.blockers(of: id).map { name(of: $0, ctx) }.joined(separator: ", "))
    }

    private func name(of id: ToolID, _ ctx: AppContext) -> String {
        ctx.tools.first { $0.id == id }?.name ?? id.rawValue
    }

    private func refusesBusy(_ tool: ToolStatus, _ ctx: AppContext) -> Bool {
        guard queue.isInstalling(tool.id) else { return false }
        message =
            queue.isWaiting(tool.id)
            ? waitingNote(for: tool.id, ctx) : t("%@ is still installing", name(of: tool.id, ctx))
        return true
    }

    /// A renewal of the patch is under way.
    private func refusesRenewed(_ tool: ToolStatus, _ ctx: AppContext) -> Bool {
        guard ctx.renewingPatch || ctx.checkingPatch, tool.id == .patch || tool.id.overlaps(.patch) else {
            return false
        }
        message =
            ctx.renewingPatch
            ? t("the patch is being rebuilt — wait a moment") : t("the patch is being checked — wait a moment")
        return true
    }

    private func launch(_ tool: ToolStatus, _ ctx: AppContext) {
        let job = queue.begin(tool.id)
        let (log, toolchain) = (log, ctx.toolchain)
        let install =
            installer ?? { id, log, runner, progress in
                try await ToolInstall(toolchain: toolchain, log: log, runner: runner, progress: progress).run(id)
            }
        log.step(t("installing %@", tool.name))
        job.progress.begin(tool.name)
        job.task = Task { [weak self] in
            do {
                try await install(tool.id, log, job.runner, job.progress)
                log.ok(t("%@ installed", tool.name))
                ctx.packs.forget(tool.id)
            } catch {
                // `stopAll` has logged it.
                if !Task.isCancelled { log.error(ErrorWords.of(error)) }
            }
            self?.finished(tool.id, ctx)
        }
    }

    private func finished(_ id: ToolID, _ ctx: AppContext) {
        queue.finish(id)
        ctx.refreshTools(force: true)
        ctx.packs.refresh(force: true)
        while let next = queue.takeReady() {
            if let tool = ctx.tools.first(where: { $0.id == next }) { launch(tool, ctx) }
        }
    }
}
