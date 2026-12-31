import Foundation

/// The state of the tools, found in the background, as a probe launches programs.
@MainActor
final class ToolProbe {
    private(set) var list: [ToolStatus] = []
    /// False until the first probe ends.
    private(set) var isKnown = false
    /// True where the tools or their settings have changed since the probe.
    private(set) var isOutOfDate = false
    /// The tools installed or removed since the probe.
    private(set) var changed: Set<ToolID> = []

    private let toolchain: Toolchain
    private let probe: @Sendable () -> [ToolStatus]
    private var running = false
    private var again = false

    init(toolchain: Toolchain, probe: (@Sendable () -> [ToolStatus])? = nil) {
        self.toolchain = toolchain
        self.probe = probe ?? { toolchain.status() }
    }

    func refresh(force: Bool = false) {
        if force { isOutOfDate = true }
        // The running probe may predate the change, so a forced one runs after it.
        if running { again = again || force; return }
        if isKnown && !force { return }
        running = true
        if force { toolchain.invalidate() }
        // Detached: a Task made here would run on the main actor.
        Task.detached(priority: .utility) { [weak self, probe] in
            let found = probe()
            await self?.end(with: found)
        }
    }

    /// After installs or a removal.
    func refresh(after ids: [ToolID]) {
        changed.formUnion(ids)
        refresh(force: true)
    }

    func take(_ found: [ToolStatus]) {
        list = found
        isKnown = true
    }

    private func end(with found: [ToolStatus]) {
        take(found)
        running = false
        guard again else {
            isOutOfDate = false
            changed = []
            return
        }
        again = false
        refresh(force: true)
    }
}
