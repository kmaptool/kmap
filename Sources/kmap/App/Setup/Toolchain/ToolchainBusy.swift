import Foundation

/// The reason why a tool cannot be installed, updated or removed now.
@MainActor
struct ToolchainBusy {
    let queue: InstallQueue
    let ctx: AppContext

    /// - Returns: nil if `id` is neither being installed, nor in the queue, nor just changed.
    func reason(for id: ToolID) -> String? {
        if ctx.tools.changed.contains(id) { return t("still checking…") }
        guard queue.isInstalling(id) else { return nil }
        return queue.isWaiting(id) ? waiting(id) : t("%@ is still installing", name(of: id))
    }

    /// The install that uses the tool and blocks its removal.
    func user(of id: ToolID) -> String? {
        guard let user = queue.blockers(of: id).first else { return nil }
        let name = name(of: user)
        return queue.isWaiting(user) ? t("%@ is waiting to install", name) : t("%@ is still installing", name)
    }

    /// While kmap checks or rebuilds the patch.
    func renewal(blocking id: ToolID) -> String? {
        guard id == .patch || id.overlaps(.patch) else { return nil }
        if ctx.patch.isRenewing { return t("the patch is being rebuilt — wait a moment") }
        return ctx.patch.isChecking ? t("the patch is being checked — wait a moment") : nil
    }

    func waiting(_ id: ToolID) -> String {
        t("waiting for %@", queue.blockers(of: id).map(name).joined(separator: ", "))
    }

    private func name(of id: ToolID) -> String { ctx.tools.list.first { $0.id == id }?.name ?? id.rawValue }
}
