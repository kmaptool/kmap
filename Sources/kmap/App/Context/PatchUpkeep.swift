import Foundation

/// Rebuilds the mkgmap patch of an older kmap. A missing patch is not installed.
@MainActor
final class PatchUpkeep {
    private(set) var isChecking = false
    /// No install runs meanwhile.
    private(set) var isRenewing = false

    private let toolchain: Toolchain
    private let tools: ToolProbe
    /// Runs Java.
    private let isStale: @Sendable () -> Bool

    init(toolchain: Toolchain, tools: ToolProbe, isStale: (@Sendable () -> Bool)? = nil) {
        self.toolchain = toolchain
        self.tools = tools
        self.isStale = isStale ?? { toolchain.patchIsStale }
    }

    func renewIfStale() {
        guard !isRenewing, !isChecking else { return }
        isChecking = true
        Task.detached(priority: .utility) { [weak self, toolchain, isStale] in
            let stale = isStale()
            await self?.endCheck(stale: stale)
            guard stale else { return }
            await PatchRenewal.shared.run(toolchain, log: Log())
            await self?.endRenewal()
        }
    }

    private func endCheck(stale: Bool) {
        isChecking = false
        isRenewing = stale
    }

    private func endRenewal() {
        isRenewing = false
        tools.refresh(after: [.patch])
    }
}
