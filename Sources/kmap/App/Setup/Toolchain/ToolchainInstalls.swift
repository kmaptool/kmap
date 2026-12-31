import Foundation

/// Installs and updates tools, and removes the patch.
@MainActor
final class ToolchainInstalls {
    private static let logLines = 500

    let queue = InstallQueue()
    let log = Log(limit: ToolchainInstalls.logLines)
    private(set) var message: String?
    private(set) var question: ToolQuestion?

    private let installer: InstallAction?
    private var isMessageCurrent: () -> Bool = { true }

    init(installer: InstallAction?) { self.installer = installer }

    func tick(_ ctx: AppContext) {
        if !isMessageCurrent() { say(nil) }
    }

    /// - Parameter isCurrent: a message about a passing state goes with the state.
    func say(_ text: String?, while isCurrent: @escaping () -> Bool = { true }) {
        message = text
        isMessageCurrent = isCurrent
    }

    func update(_ tool: ToolStatus, _ ctx: AppContext) {
        guard !isBusy(tool.id, ctx) else { return }
        switch ToolUpdateAction(for: tool, ctx) {
        case .nothing(let reason):
            say(reason, while: { ToolUpdateAction(for: tool, ctx) == .nothing(reason) })
            // Another kmap may have fetched it already.
            if ctx.packs.news[tool.id] != nil { ctx.packs.forget(tool.id) }
        case .install: install(tool, ctx)
        case .fetch: start(tool, ctx, isUpdate: true)
        }
    }

    /// With a question if it runs as root.
    func install(_ tool: ToolStatus, _ ctx: AppContext) {
        guard !isBusy(tool.id, ctx) else { return }
        if let command = PackageInstall.rootCommand(for: tool.id) {
            question = .installAsRoot(tool.id)
            say(t("this installs a system package as root:  %@   (y/n)", command))
        } else {
            start(tool, ctx)
        }
    }

    /// Except those that need root or another tool first.
    func installAllMissing(_ ctx: AppContext) {
        // During the check the list is not shown.
        guard ctx.tools.isKnown else { return }
        let missing = missing(ctx)
        guard !missing.isEmpty else { return sayNothingIsLeft(ctx) }
        let asRoot = missing.filter { $0.installable && PackageInstall.rootCommand(for: $0.id) != nil }
        let blocked = missing.filter { !$0.installable }
        let left = Set((asRoot + blocked).map(\.id))
        for tool in missing where !left.contains(tool.id) { start(tool, ctx) }
        guard !left.isEmpty else { return }

        let names = asRoot.map(\.name).joined(separator: ", ")
        let words = blocked.map { "\($0.name): \(Self.obstacle(to: $0))" }
        let all = (names.isEmpty ? [] : [t("needs root, press Enter on its row: %@", names)]) + words
        say(all.joined(separator: "; ")) { [weak self] in
            guard let now = self?.missing(ctx) else { return false }
            return left.isSubset(of: now.map(\.id)) && blocked.allSatisfy { Self.isBlocked($0.id, ctx) }
        }
    }

    /// Only the patch can be removed.
    func askToRemove(_ tool: ToolStatus, _ ctx: AppContext) {
        guard canRemove(tool, ctx) else { return }
        question = .remove(tool.id)
        say(t("remove %@?  (y/n)", tool.name))
    }

    func answer(_ isYes: Bool, _ ctx: AppContext) {
        let asked = question
        question = nil
        say(nil)
        guard isYes, let asked, let tool = ctx.tools.list.first(where: { $0.id == asked.tool }) else { return }
        switch asked {
        case .installAsRoot: start(tool, ctx)
        case .remove: if canRemove(tool, ctx) { remove(tool, ctx) }
        }
    }

    func stopAll() {
        queue.stopAll()
        log.warn(t("stopped"))
        say(nil)
    }

    private func sayNothingIsLeft(_ ctx: AppContext) {
        say(t("nothing left to install"), while: { [weak self] in self?.missing(ctx).isEmpty == true })
    }

    private func missing(_ ctx: AppContext) -> [ToolStatus] {
        let busy = ToolchainBusy(queue: queue, ctx: ctx)
        return ctx.tools.list.filter { !$0.isFinished && !$0.isOptional && busy.reason(for: $0.id) == nil }
    }

    private static func isBlocked(_ id: ToolID, _ ctx: AppContext) -> Bool {
        ctx.tools.list.contains { $0.id == id && !$0.installable }
    }

    private static func obstacle(to tool: ToolStatus) -> String {
        tool.note ?? t("%@ has to be installed by hand", tool.name)
    }

    private func isBusy(_ id: ToolID, _ ctx: AppContext) -> Bool {
        let busy = ToolchainBusy(queue: queue, ctx: ctx)
        return refuses { busy.reason(for: id) }
    }

    private func refuses(_ reason: @escaping () -> String?) -> Bool {
        guard let text = reason() else { return false }
        say(text, while: { reason() == text })
        return true
    }

    // MARK: Removal

    private func canRemove(_ tool: ToolStatus, _ ctx: AppContext) -> Bool {
        let busy = ToolchainBusy(queue: queue, ctx: ctx)
        guard !refuses({ busy.reason(for: tool.id) ?? busy.user(of: tool.id) }) else { return false }
        guard tool.id == .patch, tool.removable else {
            say(t("%@ cannot be removed", tool.name))
            return false
        }
        return !refuses { busy.renewal(blocking: tool.id) }
    }

    private func remove(_ tool: ToolStatus, _ ctx: AppContext) {
        do {
            try PatchRemoval(toolchain: ctx.toolchain, log: log, isUnused: tool.isUnused).run()
            say(t("%@ removed", tool.name))
            ctx.tools.refresh(after: [tool.id])
        } catch {
            say(ErrorWords.of(error))
        }
    }

    // MARK: Installs

    private func start(_ tool: ToolStatus, _ ctx: AppContext, isUpdate: Bool = false) {
        guard isUpdate || !tool.isFinished else { return say(t("%@ is already installed", tool.name)) }
        guard tool.installable else {
            return say(Self.obstacle(to: tool), while: { Self.isBlocked(tool.id, ctx) })
        }
        let busy = ToolchainBusy(queue: queue, ctx: ctx)
        guard !refuses({ busy.renewal(blocking: tool.id) }) else { return }
        if queue.admit(tool.id) {
            say(nil)
            launch(tool, ctx)
        } else {
            _ = isBusy(tool.id, ctx)
        }
    }

    private func launch(_ tool: ToolStatus, _ ctx: AppContext) {
        let job = queue.begin(tool.id)
        let (log, toolchain) = (log, ctx.toolchain)
        let install: InstallAction =
            installer ?? { id, log, runner, progress in
                try await ToolInstall(toolchain: toolchain, log: log, runner: runner, progress: progress).run(id)
            }
        log.step(t("installing %@", tool.name))
        job.progress.begin(tool.name)
        job.task = Task { [weak self] in
            var isInstalled = false
            do {
                try await install(tool.id, log, job.runner, job.progress)
                isInstalled = true
                log.ok(t("%@ installed", tool.name))
                ctx.packs.forget(tool.id)
            } catch {
                // A stop is logged already.
                if !Task.isCancelled { log.error(ErrorWords.of(error)) }
            }
            self?.finish(tool.id, isInstalled: isInstalled, ctx)
        }
    }

    private func finish(_ id: ToolID, isInstalled: Bool, _ ctx: AppContext) {
        queue.finish(id)
        ctx.tools.refresh(after: isInstalled ? [id] : [])
        ctx.packs.refresh(force: true)
        while let next = queue.takeReady() {
            if let tool = ctx.tools.list.first(where: { $0.id == next }) { launch(tool, ctx) }
        }
    }
}
