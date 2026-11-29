import Foundation

#if canImport(FoundationNetworking)
// URLSession lives in a module of its own outside Apple's platforms.
import FoundationNetworking
#endif

/// What the machine's own package manager installs for kmap.
extension Toolchain {
    /// Asks the machine's own package manager for something kmap does not ship.
    ///
    /// Refuses before running anything where root is needed and sudo would ask for a
    /// password: children get /dev/null for stdin, so the prompt would hang unseen.
    func installSystemPackage(
        _ what: PackageManager.Need,
        log: Log,
        runner: ProcessRunner,
        progress: InstallProgress? = nil
    ) async throws {
        guard let manager = PackageManager.detect() else {
            throw InstallError.unsupported(
                t(
                    "no package manager kmap knows was found — install %@ by hand",
                    what.spokenName
                )
            )
        }
        let privilege = Privilege.forInstalling(with: manager)
        guard let command = manager.command(for: what, privilege: privilege) else {
            throw InstallError.unsupported(
                t(
                    "%1$@ has no name for %2$@ that kmap knows",
                    manager.spokenName,
                    what.spokenName
                )
            )
        }
        guard command.runnable else {
            // A root install where sudo wants a password: report the exact command instead.
            throw InstallError.unsupported(
                t(
                    "this needs a root password, which kmap cannot ask for from here. Run:  %@",
                    manager.spokenCommand(for: what, privilege: privilege) ?? ""
                )
            )
        }

        progress?.step(t("installing %1$@ with %2$@", what.spokenName, manager.spokenName))
        log.step(t("installing %1$@ with %2$@", what.spokenName, manager.spokenName))
        guard let executable = Platform.which(command.executable) else {
            throw InstallError.unsupported(
                t(
                    "%@ is not where it said it was",
                    command.executable
                )
            )
        }
        if let refresh = manager.refreshCommand(privilege: privilege),
            let refresher = Platform.which(refresh.executable)
        {
            // A list that will not refresh, say for 1 dead source, still may install.
            do {
                // Alone: a stop must not reach the dpkg it runs, halfway through a package.
                try await runner.run(
                    refresher,
                    refresh.arguments,
                    environment: ["DEBIAN_FRONTEND": "noninteractive"],
                    alone: true
                ) {
                    line in log.output(line)
                }
            } catch ProcessRunner.RunError.cancelled {
                // A stop, not a list that would not refresh.
                throw ProcessRunner.RunError.cancelled
            } catch is CancellationError {
                throw CancellationError()
            } catch {
                log.warn("could not refresh the package lists: \(ErrorWords.of(error))")
            }
        }
        // apt refuses to run without this when there is no terminal to ask questions on.
        try await runner.run(
            executable,
            command.arguments,
            environment: ["DEBIAN_FRONTEND": "noninteractive"],
            alone: true
        ) { line in
            log.output(line)
        }
        invalidate()
        log.ok(t("%@ installed", what.spokenName))
    }
}
