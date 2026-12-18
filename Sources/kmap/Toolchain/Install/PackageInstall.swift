import Foundation

struct PackageInstall: InstallStep {
    /// Or apt asks, with no terminal to answer on.
    private static let environment = ["DEBIAN_FRONTEND": "noninteractive"]

    let context: InstallContext
    let package: PackageManager.Need
    var manager = PackageManager.detect()
    var privilege: @Sendable (PackageManager) -> Privilege = { Privilege.forInstalling(with: $0) }
    var which: @Sendable (String) -> String? = { Platform.which($0) }

    /// The command to be confirmed. Nil where none runs as root, or sudo needs a password.
    static func rootCommand(for id: ToolID) -> String? {
        guard let package = id.package, let manager = PackageManager.detect() else { return nil }
        let privilege = Privilege.forInstalling(with: manager)
        guard privilege == .passwordlessSudo else { return nil }
        return manager.spokenCommand(for: package, privilege: privilege)
    }

    func run() async throws {
        guard let manager else {
            throw InstallError(
                t("no supported package manager found — install %@ by hand", package.spokenName)
            )
        }
        let privilege = privilege(manager)
        guard let command = manager.command(for: package, privilege: privilege) else {
            throw InstallError(
                t("no %1$@ package listed for %2$@", manager.spokenName, package.spokenName)
            )
        }
        // A password prompt would hang unseen.
        guard command.runnable else {
            throw InstallError(
                t(
                    "a root password is required and cannot be entered here. Run:  %@",
                    manager.spokenCommand(for: package, privilege: privilege) ?? ""
                )
            )
        }
        begin(t("installing %1$@ with %2$@", package.spokenName, manager.spokenName))
        guard let executable = which(command.executable) else {
            throw InstallError(t("%@ is no longer at the path where it was found", command.executable))
        }
        try await refresh(manager, privilege)
        try await run(executable, command.arguments)
        toolchain.invalidate()
        log.ok(t("%@ installed", package.spokenName))
    }

    /// A failed refresh is only a warning: 1 dead source fails it.
    private func refresh(_ manager: PackageManager, _ privilege: Privilege) async throws {
        guard let command = manager.refreshCommand(privilege: privilege),
            let executable = which(command.executable)
        else { return }
        do {
            try await run(executable, command.arguments)
        } catch {
            if error.isStop { throw error }
            log.warn("could not refresh the package lists: \(ErrorWords.of(error))")
        }
    }

    /// Alone: a stop is not to reach dpkg halfway through a package.
    private func run(_ executable: String, _ arguments: [String]) async throws {
        try await runner.run(executable, arguments, environment: Self.environment, alone: true) { log.output($0) }
    }
}
